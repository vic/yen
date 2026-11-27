{
  description = "Yen — pure-Nix reactive Datalog & Cycle.js configuration framework (zero dependencies)";

  outputs =
    _:
    let
      yen = import ./.;
    in
    {
      inherit (yen)
        lib
        eval
        mkFlake
        at
        types
        reduce
        cycle
        ;
      tests = import ./tests.nix;
    };
}
