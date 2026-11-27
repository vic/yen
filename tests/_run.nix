# Pure-Nix runner evaluating all `{ expr; expected; }` test specs across suites.
let
  b = builtins;
  suites = import ../tests.nix;
  evalCase = suiteName: caseName: spec: {
    name = "${suiteName}.${caseName}";
    ok = spec.expr == spec.expected;
    inherit (spec) expr expected;
  };
  results = b.concatMap (s: map (c: evalCase s c suites.${s}.${c}) (b.attrNames suites.${s})) (
    b.attrNames suites
  );
  failed = b.filter (r: !r.ok) results;
in
{
  inherit results failed;
  summary = {
    ok = failed == [ ];
    total = b.length results;
    passed = b.length results - b.length failed;
    failedNames = map (r: r.name) failed;
    firstFailure = if failed == [ ] then null else b.head failed;
  };
}
