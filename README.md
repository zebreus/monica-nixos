# monica-nixos

[Monica](https://github.com/monicahq/monica) 6, the personal relationship manager, for NixOS. nixpkgs has only Monica 4, as `pkgs.monica` and `services.monica`. This flake adds Monica 6 next to it:

- `monica_6`, from Monica's release, which comes with its PHP dependencies and its built frontend;
- `monica_6-from-source`, the same release built from its source;
- `services.monica_6`, a NixOS module that runs Monica with PostgreSQL, php-fpm, nginx, a queue worker and the scheduler. [nix/module.md](nix/module.md) explains how to use it;
- NixOS tests for both packages, which `nix flake check` runs.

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
            services.monica_6 = {
              enable = true;
              hostName = "monica.example.org";
              settings.APP_KEY_FILE = "/run/secrets/monica-key";
            };
          }
        ];
      };
    };
}
```

To build Monica from its source, set `services.monica_6.package = pkgs.monica_6-from-source`.
