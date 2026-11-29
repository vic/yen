# Entry point of the "Try it" drawer: what a browser guest evaluates.
#   page pageDir: one documentation page, without the docs fleet engine.
#     `checks`: the page module called with the arguments the docs fleet gives it.
#     `yen`: the page's example files (`_files`) as a Yen fleet, for `yen.ok` and `yen.out`.
#   template.names / template.eval: the starter templates that need no nixpkgs, evaluated as
#     their flake does (`dir/modules`). ../default.nix checks every one; ../flake.nix publishes the names.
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
  docsModule = import (root + "/docs/modules/fleet.nix") (engineArgs // { yen = { }; });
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
  templateArgs = {
    noflake = {
      inherit std;
    };
    kits-homelab.inputs.yen-std = std;
    non-nixos.inputs = { };
    multi-platform.inputs.yen-std = std;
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
    names = b.attrNames templateArgs;
    eval =
      {
        name,
        dir ? root + "/templates/${name}",
      }:
      yenPkg.eval {
        args = templateArgs.${name};
        modules = dir + "/modules";
      };
  };
}
