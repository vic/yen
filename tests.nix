# Yen test suites, compatible with `fastest` (`tests.<suite>.<test> = { expr; expected; }`).
let
  b = builtins;
  inherit (import ./.) loader;
  self = loader.unite loader.self (loader.leavesOf [ "tests" ] ./tests) self;
  isSuite = n: (b.readDir ./tests).${n} == "regular" && b.match "[^_].*\\.nix" n != null;
in
b.listToAttrs (
  map (n: {
    name = loader.stem n;
    value = self.tests.${loader.stem n};
  }) (b.filter isSuite (b.attrNames (b.readDir ./tests)))
)
