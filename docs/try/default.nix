# Entry point of the "Try it" drawer: what a browser guest evaluates.
#   page pageDir: one documentation page, without the docs fleet engine.
#     `checks`: the page module called with the arguments the docs fleet gives it.
#     `yen`: the page's example files (`_files`) as a Yen fleet, for `yen.ok` and `yen.out`.
#   template.shown / template.eval: every starter template, evaluated as its flake does
#     (`dir/modules`) but without nixpkgs. `shown` lists what the guest shell evaluates:
#     `yen.out` where no nixpkgs is needed, else the host names (a NixOS system needs nixpkgs).
#     ../default.nix checks every one; ../flake.nix publishes `shown`.
{ root }:
let
  b = builtins;
  yenPkg = import root;
  std = import (root + "/std") yenPkg;
  agent = import (root + "/agent") yenPkg;
  engineArgs = {
    inherit (yenPkg)
      at
      types
      reduce
      cycle
      ;
    inherit (yenPkg.lib) datalog;
  };
  docsModule = import (root + "/docs/modules/fleet.nix") (
    engineArgs
    // {
      yen = { };
      inherit yenPkg std;
      rootDir = root;
    }
  );
  inherit (docsModule.yen.helpers) docs;
  pageArgs = engineArgs // {
    yen.helpers.docs = docs;
    inherit yenPkg std agent;
    rootDir = root;
  };
  pageChecks =
    pageDir:
    (
      pageFn:
      b.foldl' (acc: p: acc // p.checks) { } (
        b.attrValues (pageFn (b.intersectAttrs (b.functionArgs pageFn) pageArgs)).yen.page
      )
    )
      (import (pageDir + "/page.nix"));
  pageFleet =
    files:
    yenPkg.eval {
      args = {
        inherit std agent;
        inputs.yen-std = std;
      };
      modules = [
        files
        docs.stdOut
      ];
    };
  # args: what the template's flake passes to mkFlake, minus nixpkgs.
  # shown: arguments after `nix eval --json -f _try.nix` in the guest shell.
  fullOut = [
    "yen.ok"
    "yen.out"
  ];
  # these templates build NixOS systems in `out`, which needs nixpkgs
  hostNames = [
    "yen.ok"
    "yen.out.nixosConfigurations --apply builtins.attrNames"
  ];
  templates = {
    noflake = {
      args = {
        inherit std;
      };
      shown = fullOut;
    };
    kits-homelab = {
      args.inputs.yen-std = std;
      shown = fullOut;
    };
    non-nixos = {
      args.inputs = { };
      shown = fullOut;
    };
    multi-platform = {
      args.inputs.yen-std = std;
      shown = fullOut;
    };
    minimal = {
      args = {
        inherit std;
        inputs.yen-std = std;
      };
      shown = hostNames;
    };
    fleet = {
      args = {
        inherit std;
        inputs.yen-std = std;
      };
      shown = hostNames;
    };
  };
in
{
  page =
    pageDir:
    (checks: {
      inherit checks;
      ok = b.all (v: v) (b.attrValues checks);
    })
      (pageChecks pageDir)
    // (if b.pathExists (pageDir + "/_files") then { yen = pageFleet (pageDir + "/_files"); } else { });

  template = {
    names = b.attrNames templates;
    shown = b.mapAttrs (_: t: t.shown) templates;
    eval =
      {
        name,
        dir ? root + "/templates/${name}",
      }:
      yenPkg.eval {
        inherit (templates.${name}) args;
        modules = dir + "/modules";
      };
  };
}
