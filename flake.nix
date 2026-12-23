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
      # Replaces the Monica 4 of nixpkgs.
      overlays.default = final: prev: {
        monica = final.callPackage ./nix/package.nix { };
      };

      packages = forAllSystems (pkgs: {
        inherit (pkgs) monica;
        default = pkgs.monica;
      });

      # Its package is pkgs.monica, from the overlay.
      nixosModules.default = ./nix/module.nix;

      checks = forAllSystems (pkgs: {
        inherit (pkgs) monica;
        nixos = pkgs.testers.runNixOSTest (import ./nix/test.nix self.nixosModules.default);
      });

      formatter = forAllSystems (pkgs: pkgs.nixfmt-tree);
    };
}
