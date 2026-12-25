# Yen documentation fleet (zero external inputs).
# Every documentation page is a Yen instance whose examples are evaluated and checked by Yen itself.
let
  b = builtins;
  yen = import ./..;
  std = import ../std yen;
  agent = import ../agent yen;

  fleet = yen.eval {
    args = {
      inherit std agent;
      yenPkg = yen;
      rootDir = ./..;
    };
    modules = [
      ./modules
      ./examples
    ];
  };

  fleetAssertions = fleet.out.assertions or { };

  # The "Try it" drawer evaluates one page through ./try; it must see the same checks as the fleet.
  try = import ./try { root = ./..; };
  pageDirs = b.attrNames (b.readDir ./examples);
  tryChecks = dir: (try.page (./examples + "/${dir}")).checks;
  tryKeys = b.concatMap (d: map (k: "${d}.${k}") (b.attrNames (tryChecks d))) pageDirs;
  isPageKey = k: b.any (d: b.substring 0 (b.stringLength d + 1) k == "${d}.") pageDirs;
  tryValuePage = "args-and-flake-outputs";
  tryValueChecks = tryChecks tryValuePage;
  tryTemplates = try.template;

  assertions = fleetAssertions // {
    "try.page-check-names" =
      b.all (k: fleetAssertions ? ${k}) tryKeys
      && b.length tryKeys == b.length (b.filter isPageKey (b.attrNames fleetAssertions));
    "try.page-check-values" =
      tryValueChecks != { }
      && b.all (k: tryValueChecks.${k} == fleetAssertions."${tryValuePage}.${k}") (
        b.attrNames tryValueChecks
      );
    # every template directory gets a hero "try it" button, so each needs a try entry that evaluates
    "try.templates-ok" =
      tryTemplates.names == b.attrNames (b.readDir ../templates)
      && b.all (name: (tryTemplates.eval { inherit name; }).ok) tryTemplates.names;
    # the REPL tuios opens for every page and template: minimal start lines and a docs-pane tour
    # that evaluates (its examples come from the fleet)
    "try.repl-start" =
      b.attrNames try.start.pages == pageDirs
      && b.attrNames try.start.templates == tryTemplates.names
      && b.all (l: l != [ ]) (b.attrValues try.start.pages ++ b.attrValues try.start.templates);
    "try.repl-tour" =
      b.attrNames try.docs.pages == pageDirs
      && b.attrNames try.docs.templates == tryTemplates.names
      && b.all (s: b.isString s && s != "") (
        b.attrValues try.docs.pages ++ b.attrValues try.docs.templates
      )
      && b.all (d: b.isString (try.repl.page (./examples + "/${d}")).help) pageDirs
      && b.all (name: b.isString (try.repl.template { inherit name; }).help) tryTemplates.names;
  };
  failed = b.filter (k: !assertions.${k}) (b.attrNames assertions);
  total = b.length (b.attrNames assertions);
in
{
  inherit fleet;
  pages = fleet.out.pages or { };
  devTasks = fleet.out.devTasks or [ ];
  repoFiles = fleet.out.repoFiles or { };
  siteFiles = fleet.out.siteFiles or { };
  tests = {
    inherit assertions failed;
    summary = {
      ok = fleet.ok && failed == [ ];
      fleetOk = fleet.ok;
      fleetErrors = fleet.errors;
      fleetViolations = fleet.check.violations;
      inherit total failed;
      passed = total - b.length failed;
    };
  };
}
