{
  description = "Chippy - A simple, modular scripting language";

  # Each upstream input is pinned to a release tag. The tag is the single
  # source of truth for the package version (see `versionOf` in pkgs/default.nix,
  # which reads the tag back from flake.lock).
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    chippy-src = {
      url = "git+https://codeberg.org/ideumi/chippy?ref=refs/tags/V-1.1.7";
      flake = false;
    };
    boxflinger = {
      url = "git+https://codeberg.org/ideumi/boxflinger?ref=refs/tags/V-1.0.13";
      flake = false;
    };
    depthfinder-src = {
      url = "git+https://codeberg.org/ideumi/depthfinder?ref=refs/tags/V-1.0.16";
      flake = false;
    };
    dfn-mounter-src = {
      url = "git+https://codeberg.org/ideumi/dfn-mounter?ref=refs/tags/V-1.0.7";
      flake = false;
    };
  };

  outputs =
    inputs@{ self, nixpkgs, ... }:
    let
      lib = nixpkgs.lib;
      forEachLinuxSystem = lib.genAttrs [
        "x86_64-linux"
        "aarch64-linux"
      ];
    in
    {
      overlays.default = import ./pkgs inputs;

      packages = forEachLinuxSystem (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          # Apply only our overlay on top of nixpkgs, without re-evaluating
          # the whole package set the way `pkgs.extend` would.
          ours = lib.fix (ours: self.overlays.default (pkgs // ours) pkgs);
        in
        ours // { default = ours.chippy; }
      );

      devShells = forEachLinuxSystem (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          packages = self.packages.${system};
        in
        {
          default = pkgs.mkShell {
            name = "chippy-dev";
            packages = [
              packages.chippy
              packages.chippy.go
              pkgs.gopls
              packages.depthfinder
              packages.dfn-mounter
              pkgs.nixfmt-tree
            ];
            # chippy finds its own standard library; add Boxflinger on top.
            CHIP_LIB_PATH = "${packages.chippy-boxflinger}/lib/chippy";
          };
        }
      );

      checks = forEachLinuxSystem (
        system:
        import ./checks {
          pkgs = nixpkgs.legacyPackages.${system};
          packages = self.packages.${system};
          module = self.nixosModules.default;
        }
      );

      formatter = forEachLinuxSystem (system: nixpkgs.legacyPackages.${system}.nixfmt-tree);

      nixosModules.default = import ./module.nix self;
    };
}
