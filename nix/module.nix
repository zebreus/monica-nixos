{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.monica_6;
  inherit (lib) mkOption types;

  # The limits of Monica's Docker images: an account import can have 512 MB.
  php = pkgs.php84.buildEnv {
    extraConfig = ''
      memory_limit = 512M
      upload_max_filesize = 512M
      post_max_size = 512M
    '';
  };
  artisan = "${lib.getExe php} ${cfg.package}/artisan";

  secrets = lib.filterAttrs (name: _: lib.hasSuffix "_FILE" name) cfg.settings;
  environment = lib.mapAttrs (
    _: value: if lib.isBool value then lib.boolToString value else toString value
  ) (removeAttrs cfg.settings (lib.attrNames secrets));

  # Only the setup has the settings: it caches them in /run/monica_6, where
  # the others read them. When it runs again, it makes that folder again, so
  # they restart with it.
  afterSetup = {
    requires = [ "monica_6-setup.service" ];
    after = [ "monica_6-setup.service" ];
    partOf = [ "monica_6-setup.service" ];
  };
  serviceConfig = {
    User = "monica_6";
    Group = "monica_6";
    StateDirectory = "monica_6";
    StateDirectoryMode = "0700";
    UMask = "0077";

    LockPersonality = true;
    NoNewPrivileges = true;
    PrivateDevices = true;
    PrivateTmp = true;
    ProtectClock = true;
    ProtectControlGroups = true;
    ProtectHome = true;
    ProtectHostname = true;
    ProtectKernelLogs = true;
    ProtectKernelModules = true;
    ProtectKernelTunables = true;
    ProtectSystem = "full";
    RestrictRealtime = true;
    RestrictSUIDSGID = true;
    SystemCallArchitectures = "native";
    SystemCallFilter = [ "@system-service" ];
  };
  worker =
    description: command:
    afterSetup
    // {
      inherit description;
      wantedBy = [ "multi-user.target" ];
      serviceConfig = serviceConfig // {
        ExecStart = "${artisan} ${command}";
        Restart = "always";
      };
    };
in
{
  options.services.monica_6 = {
    enable = lib.mkEnableOption "Monica 6, a personal relationship manager";

    package = lib.mkPackageOption pkgs "monica_6" { };

    hostName = mkOption {
      type = types.str;
      example = "monica.example.org";
      description = ''
        The name of the nginx virtual host that serves Monica. Monica's links
        are always HTTPS, so add TLS to it, or put a reverse proxy with TLS in
        front.
      '';
    };

    flags = mkOption {
      type = types.attrsOf types.bool;
      default = { };
      example = {
        carddav = true;
        file-upload = true;
      };
      description = ''
        Monica's flags, switched on or off for every account. `monica_6
        monica:list-flags` lists them.
      '';
    };

    settings = mkOption {
      type = types.submodule {
        freeformType =
          with types;
          attrsOf (oneOf [
            bool
            int
            str
            path
          ]);
        options = {
          APP_URL = mkOption {
            type = types.str;
            default = "https://${cfg.hostName}";
            defaultText = lib.literalExpression ''"https://''${config.services.monica_6.hostName}"'';
            description = "The URL that Monica is reached at.";
          };
          APP_KEY_FILE = mkOption {
            type = types.path;
            example = "/run/secrets/monica-key";
            description = ''
              A file with the key that Monica encrypts with. Make it with
              `echo base64:$(head -c 32 /dev/urandom | base64)`. Monica can't
              read what it encrypted with another key, like the secrets of
              two-factor logins.
            '';
          };
        };
      };
      default = { };
      example = {
        MONICA_REGISTRATION_ENABLED = false;
        MAIL_MAILER = "smtp";
        MAIL_HOST = "mail.example.org";
        MAIL_PORT = 465;
        MAIL_USERNAME = "monica@example.org";
        MAIL_PASSWORD_FILE = "/run/secrets/monica-mail";
        MAIL_FROM_ADDRESS = "monica@example.org";
      };
      description = ''
        Monica's settings, which
        [.env.example](https://github.com/monicahq/monica/blob/main/.env.example)
        describes. A setting whose name ends in `_FILE` is the file that has
        the value of the setting without the suffix: `MAIL_PASSWORD_FILE` sets
        `MAIL_PASSWORD`. Use them for secrets, which then stay out of the Nix
        store.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    services.monica_6.settings = {
      # Monica caches its configuration only in production.
      APP_ENV = "production";
      DB_CONNECTION = "pgsql";
      DB_HOST = "/run/postgresql";
      DB_DATABASE = "monica_6";
      DB_USERNAME = "monica_6";
      QUEUE_CONNECTION = "database";
      # Without it, accounts have the limits of the cloud's free plan.
      MONICA_SELF_HOSTED = lib.mkDefault true;
      LOG_CHANNEL = lib.mkDefault "syslog";
    };

    users.users.monica_6 = {
      isSystemUser = true;
      group = "monica_6";
    };
    users.groups.monica_6 = { };

    # Monica's artisan, for commands like monica:make-administrator.
    environment.systemPackages = [
      (pkgs.writeShellScriptBin "monica_6" ''
        exec ${lib.getExe' pkgs.util-linux "runuser"} -u monica_6 -- ${artisan} "$@"
      '')
    ];

    services.postgresql = {
      enable = true;
      ensureDatabases = [ "monica_6" ];
      ensureUsers = [
        {
          name = "monica_6";
          ensureDBOwnership = true;
        }
      ];
    };

    systemd.services = {
      monica_6-setup = {
        description = "Setup of Monica";
        wantedBy = [ "multi-user.target" ];
        requires = [ "postgresql.target" ];
        after = [ "postgresql.target" ];
        inherit environment;
        serviceConfig = serviceConfig // {
          Type = "oneshot";
          RemainAfterExit = true;
          RuntimeDirectory = "monica_6";
          RuntimeDirectoryMode = "0700";
          LoadCredential = lib.mapAttrsToList (
            name: file: "${lib.removeSuffix "_FILE" name}:${file}"
          ) secrets;
        };
        script = ''
          for secret in "$CREDENTIALS_DIRECTORY"/*; do
            export "''${secret##*/}=$(< "$secret")"
          done
          # The target of public/storage, and the compiled views, whose folder
          # Laravel needs to exist.
          mkdir -p /var/lib/monica_6/{app/public,framework/views}
          # The database first: Monica only caches its configuration once the
          # database has the table of its cache.
          ${artisan} monica:setup --force --deploy
          ${artisan} monica:setup --force --build
        ''
        + lib.concatStrings (
          lib.mapAttrsToList (flag: on: ''
            ${artisan} monica:switch-flag ${lib.escapeShellArg flag} ${if on then "on" else "off"} --every-account
          '') cfg.flags
        );
      };
      monica_6-queue = worker "Queue worker of Monica" "queue:work --sleep=10 --timeout=0 --tries=3 --queue=high,default,low";
      monica_6-scheduler = worker "Scheduler of Monica" "schedule:work";
      phpfpm-monica_6 = afterSetup;
    };

    services.phpfpm.pools.monica_6 = {
      user = "monica_6";
      group = "monica_6";
      phpPackage = php;
      settings = {
        "listen.owner" = config.services.nginx.user;
        "listen.group" = config.services.nginx.group;
        pm = "ondemand";
        "pm.max_children" = 16;
      };
    };

    services.nginx = {
      enable = true;
      virtualHosts.${cfg.hostName} = {
        root = "${cfg.package}/public";
        extraConfig = "client_max_body_size 512m;";
        locations."/".tryFiles = "$uri /index.php$is_args$args";
        locations."= /index.php".extraConfig = ''
          fastcgi_pass unix:${config.services.phpfpm.pools.monica_6.socket};
        '';
      };
    };
  };

  # Not doc = ./module.md, which only builds in nixpkgs' manual: elsewhere the
  # manual has neither this module's options nor redirects for its ids.
  meta.maintainers = [ lib.maintainers.zebreus ];
}
