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

  assertions = fleet.out.assertions or { };
  failed = b.filter (k: !assertions.${k}) (b.attrNames assertions);
  total = b.length (b.attrNames assertions);
in
{
  inherit fleet;
  pages = fleet.out.pages or { };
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
