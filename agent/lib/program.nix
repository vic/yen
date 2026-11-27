# Structured patch programs (`add`, `set`, `retract`) over canonical Yen refs.
yen:
let
  b = builtins;

  # `add`: declare/add a new instance or aspect fragment
  add = spec: {
    __yenOp = "add";
    inherit spec;
  };

  # `set`: bind ranked aspect settings on a target scope/instance ref
  set =
    {
      at,
      aspect,
      settings,
    }:
    {
      __yenOp = "set";
      inherit at aspect settings;
    };

  # `retract`: drop an aspect ref from a target scope/instance ref (or whole subtree)
  retract =
    {
      at,
      aspect,
      subtree ? false,
    }:
    {
      __yenOp = "retract";
      inherit at aspect subtree;
    };

  compileOp =
    idx: op:
    if op.__yenOp == "add" then
      op.spec
    else if op.__yenOp == "set" then
      {
        yen.aspects."__prog_set_${toString idx}" = {
          inherit (op) at;
          set = [ (op.aspect op.settings) ];
        };
      }
    else if op.__yenOp == "retract" then
      {
        yen.aspects."__prog_retract_${toString idx}" = {
          inherit (op) at;
          drop = if op.subtree then { subtree = [ op.aspect ]; } else [ op.aspect ];
        };
      }
    else
      { };

  toModules = ops: b.genList (i: compileOp i (b.elemAt ops i)) (b.length ops);
in
{
  inherit
    add
    set
    retract
    toModules
    ;
}
