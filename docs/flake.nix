{
  description = "Yen documentation fleet and real NixOS/Home Manager e2e checks";

  inputs = {
    nixpkgs.url = "https://nixos.org/channels/nixos-unstable/nixexprs.tar.xz";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs:
    let
      b = builtins;
      rootDir = ./..;
      yen = import rootDir;
      std = import (rootDir + "/std") yen;
      pureDocs = import ./default.nix;
      e2e = import ./e2e.nix {
        inherit yen std rootDir;
        inherit (inputs) nixpkgs home-manager;
      };

      allAssertions =
        pureDocs.tests.assertions
        // b.listToAttrs (
          map (k: {
            name = "e2e.${k}";
            value = e2e.assertions.${k};
          }) (b.attrNames e2e.assertions)
        );
      allFailed = b.filter (k: !allAssertions.${k}) (b.attrNames allAssertions);
      allTotal = b.length (b.attrNames allAssertions);

      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
        "x86_64-darwin"
      ];
      forSystems =
        f:
        b.listToAttrs (
          map (sys: {
            name = sys;
            value = f sys inputs.nixpkgs.legacyPackages.${sys};
          }) systems
        );
    in
    {
      inherit (pureDocs) fleet pages;
      inherit e2e;
      tests = {
        assertions = allAssertions;
        failed = allFailed;
        summary = {
          ok = pureDocs.fleet.ok && allFailed == [ ];
          pure = pureDocs.tests.summary;
          e2e = e2e.summary;
          total = allTotal;
          passed = allTotal - b.length allFailed;
          failed = allFailed;
        };
      };
      apps = forSystems (
        _: pkgs: {
          write-docs = {
            type = "app";
            program = toString (
              pkgs.writeShellScript "yen-write-docs" ''
                set -euo pipefail
                cp -f ${pkgs.writeText "README.md" pureDocs.pages."README.md"} README.md
                cp -f ${pkgs.writeText "CONTRIBUTING.md" pureDocs.pages."CONTRIBUTING.md"} CONTRIBUTING.md
                chmod 644 README.md CONTRIBUTING.md
                echo "Wrote README.md and CONTRIBUTING.md from docs Yen fleet."
              ''
            );
          };
        }
      );
      devShells = forSystems (
        _: pkgs: {
          default = pkgs.mkShell {
            packages = [
              pkgs.nixfmt
              pkgs.statix
            ];
          };
        }
      );
    };
}
