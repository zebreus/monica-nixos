# monica-nixos

[Monica](https://github.com/monicahq/monica) 6, the personal relationship manager, for NixOS. nixpkgs has only Monica 4. This flake has:

- a package, from Monica's release, which comes with its PHP dependencies and its built frontend;
- a NixOS module that runs Monica with PostgreSQL, php-fpm, nginx, a queue worker and the scheduler;
- a NixOS test, which `nix flake check` runs.

Monica 6 is a preview release. The module uses only a local PostgreSQL database.

## Use

```nix
{
  inputs.monica.url = "github:zebreus/monica-nixos";

  outputs =
    { nixpkgs, monica, ... }:
    {
      nixosConfigurations.server = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        modules = [
          monica.nixosModules.default
          {
            nixpkgs.overlays = [ monica.overlays.default ];
            services.monica = {
              enable = true;
              hostName = "monica.example.org";
              settings = {
                APP_KEY_FILE = "/run/secrets/monica-key";
                MONICA_REGISTRATION_ENABLED = false;
              };
            };
            services.nginx.virtualHosts."monica.example.org" = {
              enableACME = true;
              forceSSL = true;
            };
          }
        ];
      };
    };
}
```

The overlay replaces `pkgs.monica`, and the module replaces nixpkgs' module for Monica 4.

## Settings

`services.monica.settings` has the settings that Monica's [.env.example](https://github.com/monicahq/monica/blob/main/.env.example) describes. For a secret, give a file: a setting whose name ends in `_FILE` sets the setting without the suffix to the content of the file. For example, `MAIL_PASSWORD_FILE` sets `MAIL_PASSWORD`.

`APP_KEY_FILE` is necessary. Make the key with `echo base64:$(head -c 32 /dev/urandom | base64)`. Monica encrypts some data with it, for example the secrets of two-factor logins. Do not change the key.

## Administrators

The module installs `monica`, which runs Monica's artisan as the user `monica`. Run it as root. To let a user manage the instance:

```sh
monica monica:make-administrator --email=ada@example.org
```

## State

- `/var/lib/monica` has the uploaded files and the keys of the OAuth tokens.
- The PostgreSQL database `monica` has all other data.

Back up both, and the key of `APP_KEY_FILE`.

## Other hosts

When someone sets a password, Monica asks [Have I Been Pwned](https://haveibeenpwned.com/API/v3#PwnedPasswords) if the password was leaked. It sends only the first 5 characters of the password's SHA-1 hash. Monica gets the pictures from Gravatar only for users who turn on Gravatar. Monica connects to other services only if you configure them, for example a mail server or a sign-in provider.
