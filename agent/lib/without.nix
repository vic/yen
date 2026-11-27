# Counterfactual evaluation: evaluate a fleet without a specified aspect ref or module file.
yen:
let
  b = builtins;

  withoutAspect =
    {
      args ? { },
      modules,
      aspect,
    }:
    yen.eval {
      inherit args;
      modules = (if b.isList modules then modules else [ modules ]) ++ [
        (
          { yen, ... }:
          {
            yen.aspects.__yen_without = {
              at = yen.root;
              drop.subtree = [ aspect ];
            };
          }
        )
      ];
    };

  withoutFile =
    {
      args ? { },
      modules,
      file,
    }:
    yen.eval {
      inherit args;
      modules = b.filter (m: toString m != toString file) (
        if b.isList modules then modules else [ modules ]
      );
    };
in
{
  inherit withoutAspect withoutFile;
}
