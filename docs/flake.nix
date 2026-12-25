{
  description = "Yen documentation fleet, Astro Starlight site, CI devshell, and NixOS/Home Manager e2e checks";

  inputs = {
    nixpkgs.url = "https://nixos.org/channels/nixos-unstable/nixexprs.tar.xz";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixperf = {
      url = "github:ryantm/nixperf";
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

      # The "Try it" guest is aarch64 (unkernel): it fetches these closures from cache.nixos.org.
      tryPkgs = inputs.nixpkgs.legacyPackages.aarch64-linux;
      tryPins."docs/public/try/pins.json" = b.toJSON {
        nix = tryPkgs.nix.outPath;
        neovim = tryPkgs.neovim.outPath;
        tuios = tryPkgs.tuios.outPath;
        inherit (import ./try { root = rootDir; }) start docs;
      };

      allGeneratedFiles = pureDocs.repoFiles // pureDocs.siteFiles // tryPins;

      writeCmdFor = pkgs: path: content: ''
        mkdir -p "$(dirname ${pkgs.lib.escapeShellArg path})"
        cp -f ${pkgs.writeText (b.baseNameOf path) content} ${pkgs.lib.escapeShellArg path}
        chmod 644 ${pkgs.lib.escapeShellArg path}
      '';

      writeFilesScript =
        pkgs:
        pkgs.writeShellScript "yen-write-files" ''
          set -euo pipefail
          cd "$(git rev-parse --show-toplevel)"
          rm -rf docs/src/content/docs
          ${b.concatStringsSep "\n" (
            map (p: writeCmdFor pkgs p allGeneratedFiles.${p}) (b.attrNames allGeneratedFiles)
          )}
          echo "Wrote ${toString (b.length (b.attrNames pureDocs.repoFiles))} repo files and ${toString (b.length (b.attrNames pureDocs.siteFiles))} site files from docs Yen fleet."
        '';

      repoFilesCheck =
        pkgs:
        pkgs.runCommand "yen-repo-files-current" { } ''
          set -eu
          ${b.concatStringsSep "\n" (
            map (p: ''
              expected=${pkgs.writeText (b.baseNameOf p) pureDocs.repoFiles.${p}}
              actual=${rootDir + "/${p}"}
              if [ ! -f "$actual" ]; then
                echo "Missing generated repo file: ${p} (run: nix run ./docs#write-files)" >&2
                exit 1
              fi
              diff -u "$expected" "$actual" || {
                echo "Out-of-date generated repo file: ${p} (run: nix run ./docs#write-files)" >&2
                exit 1
              }
            '') (b.attrNames pureDocs.repoFiles)
          )}
          touch "$out"
        '';

      issueExtractCheck =
        pkgs:
        (
          sample:
          (
            blocks:
            (
              body:
              pkgs.runCommand "yen-issue-extract" { } ''
                set -eu
                printf '%s' ${pkgs.lib.escapeShellArg body} > body.md
                bash ${./issue/extract.sh} body.md out
                diff -r out ${sample}
                touch "$out"
              ''
            )
              (
                b.replaceStrings [ "\n" ] [ "\r\n" ] (
                  "Some text.\n\n"
                  + b.concatStringsSep "" (map (f: "```nix\n${b.readFile (sample + "/${f}")}```\n\ntext\n\n") blocks)
                  + "```sh\necho not nix\n```\n"
                )
              )
          )
            (
              b.sort b.lessThan (
                b.filter (f: b.match "block-[0-9]+\\.nix" f != null) (b.attrNames (b.readDir sample))
              )
            )
        )
          ./examples/contributing/_issue;

      cmdBin =
        pkgs: name: body:
        pkgs.writeShellScriptBin name ''
          set -euo pipefail
          cd "$(git rev-parse --show-toplevel)"
          ${body}
        '';

      devCommands = pkgs: map (t: cmdBin pkgs t.name t.body) pureDocs.devTasks;
    in
    {
      inherit (pureDocs)
        fleet
        pages
        repoFiles
        siteFiles
        ;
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
      checks = forSystems (
        _: pkgs: {
          repo-files-current = repoFilesCheck pkgs;
          issue-extract = issueExtractCheck pkgs;
        }
      );
      apps = forSystems (
        _: pkgs:
        (writeApp: {
          write-files = writeApp;
          write-docs = writeApp;
        })
          {
            type = "app";
            program = toString (writeFilesScript pkgs);
          }
      );
      devShells = forSystems (
        sys: pkgs: {
          default = pkgs.mkShell {
            name = "yen-docs";
            packages = [
              inputs.nixperf.packages.${sys}.nixperf
              pkgs.just
              pkgs.nodejs_24
              pkgs.pnpm
              pkgs.jq
              pkgs.git
              pkgs.nixfmt
              pkgs.statix
              pkgs.actionlint
              pkgs.shellcheck
              pkgs.gh
            ]
            ++ devCommands pkgs;
          };
        }
      );
    };
}
