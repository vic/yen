# One documentation page's checks, for the "Try it" drawer.
# Calls a page module directly with the arguments the docs fleet gives it, so a
# browser guest evaluates only that page's examples, not the whole docs fleet.
{
  root,
  pageDir,
}:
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
  args = engineArgs // {
    yen.helpers.docs = docsModule.yen.helpers.docs;
    inherit yenPkg std agent;
    rootDir = root;
  };
  pageFn = import (pageDir + "/page.nix");
  page = pageFn (b.intersectAttrs (b.functionArgs pageFn) args);
  checks = b.foldl' (acc: p: acc // p.checks) { } (b.attrValues page.yen.page);
in
{
  inherit checks;
  ok = b.all (v: v) (b.attrValues checks);
}
