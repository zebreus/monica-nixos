# Monica 6 {#module-services-monica_6}

[Monica](https://github.com/monicahq/monica) is a personal relationship
manager. This module runs Monica 6 with a local PostgreSQL database, php-fpm,
nginx, a queue worker and the scheduler. Monica 6 is not compatible with the
module for Monica 4, `services.monica`: it can only import a Monica 4 export.

## Basic usage {#module-services-monica_6-basic-usage}

Make the key that Monica encrypts with:

```ShellSession
$ echo base64:$(head -c 32 /dev/urandom | base64) > /run/secrets/monica-key
```

Then Monica can be deployed like this:

```nix
{
  services.monica_6 = {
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
```

Do not change the key. Monica can't read what it encrypted with another key,
like the secrets of two-factor logins.

## Settings {#module-services-monica_6-settings}

[](#opt-services.monica_6.settings) has the settings that Monica's
[.env.example](https://github.com/monicahq/monica/blob/main/.env.example)
describes. For a secret, give a file: a setting whose name ends in `_FILE` sets
the setting without the suffix to the content of the file. For example,
`MAIL_PASSWORD_FILE` sets `MAIL_PASSWORD`.

Some features are off until a flag switches them on, like CardDAV and CalDAV
with `carddav`, and photos and files with `file-upload`.
[](#opt-services.monica_6.flags) switches flags for every account.

## Administrators {#module-services-monica_6-administrators}

The module installs `monica_6`, which runs Monica's artisan as the user
`monica_6`. Run it as root. To let a user manage the instance:

```ShellSession
$ monica_6 monica:make-administrator --email=ada@example.org
```

## State {#module-services-monica_6-state}

- `/var/lib/monica_6` has the uploaded files and the keys of the OAuth tokens.
- The PostgreSQL database `monica_6` has all other data.

Back up both, and the key.

## Other hosts {#module-services-monica_6-other-hosts}

When someone sets a password, Monica asks
[Have I Been Pwned](https://haveibeenpwned.com/API/v3#PwnedPasswords) if the
password was leaked. It sends only the first 5 characters of the password's
SHA-1 hash. Monica gets the pictures from Gravatar only for users who turn on
Gravatar. Monica connects to other services only if you configure them, for
example a mail server or a sign-in provider.
