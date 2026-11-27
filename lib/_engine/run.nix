# Wires Stages 1 through 7 of the Yen reactive Datalog + Cycle.js engine.
self:
let
  h = self._core.helpers;
  s1 = self._engine."1-load";
  s2 = self._engine."2-declare";
  s3 = self._engine."3-tree";
  s4 = self._engine."4-activate";
  s5 = self._engine."5-route";
  s6 = self._engine."6-check";
  s7 = self._engine."7-query";

  eval =
    rawSpec:
    (pipe: s7.finalize pipe.loaded pipe.decl pipe.tree pipe.act pipe.routed pipe.checked) (
      h.fix (p: {
        refEnv = s2.buildRefEnv p.loaded.modules p.decl p.tree.instData;
        loaded = s1.load p.refEnv rawSpec;
        decl = s2.declare p.loaded.modules;
        tree = s3.buildTree p.decl;
        act = s4.activate p.decl p.tree;
        routed = s5.route p.decl p.tree p.act;
        checked = s6.checkAll p.loaded p.decl p.tree p.act p.routed;
      })
    );

  mkFlake = args: modules: (eval { inherit args modules; }).flake;
in
{
  inherit eval mkFlake;
}
