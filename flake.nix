{
  description = "Monica, the personal relationship manager, for NixOS, with PostgreSQL";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      forAllSystems =
        f:
        nixpkgs.lib.genAttrs [ "x86_64-linux" "aarch64-linux" ] (
          system:
          f (
            import nixpkgs {
              inherit system;
              overlays = [ self.overlays.default ];
            }
          )
        );
    in
    {
      # Next to nixpkgs' Monica 4, which is pkgs.monica.
      overlays.default = final: prev: {
        monica_6 = final.callPackage ./nix/package.nix { };
        monica_6-from-source = final.callPackage ./nix/from-source.nix { };
      };

      packages = forAllSystems (pkgs: {
        inherit (pkgs) monica_6 monica_6-from-source;
        default = pkgs.monica_6;
      });

      # Its package is pkgs.monica_6, from the overlay.
      nixosModules.default = ./nix/module.nix;

      checks = forAllSystems (pkgs: {
        inherit (pkgs) monica_6 monica_6-from-source;
        nixos = pkgs.monica_6.tests.nixos;
        nixos-from-source = pkgs.monica_6-from-source.tests.nixos;
      });

      formatter = forAllSystems (pkgs: pkgs.nixfmt-tree);
    };
}
