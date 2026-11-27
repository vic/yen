# Yen agent governance surface: `stage`, `grants`, `program` (with `retract`), `without`, `floor`.
# Zero external dependencies. Fixes Yen v1 `stage` base-arg bypass and multi-file `floor` bug.
yen:
let
  api = yen.lib or yen;
  floor = import ./lib/floor.nix api;
  grants = import ./lib/grants.nix api;
  without = import ./lib/without.nix api;
  program = import ./lib/program.nix api;
  stage = import ./lib/stage.nix {
    yen = api;
    inherit floor grants;
  };
in
{
  inherit
    floor
    grants
    without
    program
    stage
    ;
  lib = {
    inherit
      floor
      grants
      without
      program
      stage
      ;
  };
}
