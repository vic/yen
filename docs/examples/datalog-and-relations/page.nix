# Guide: Pure-Nix Datalog (`yen.relations`, `at.rule`, recursion, aggregates, proof trees).
{
  yen,
  yenPkg,
  ...
}:
let
  res = yenPkg.eval (
    {
      yen,
      at,
      types,
      reduce,
      ...
    }:
    {
      yen.kinds.node = {
        fields.peer = types.maybe yen.kinds.node;
        sinks.marks = {
          reduce = reduce.set;
          into.out =
            { node, marks, ... }:
            {
              marks.${node.name} = marks;
            };
        };
      };
      yen.kinds.root.spawns.node = _: yen.node;

      yen.node.a.peer = yen.node.b;
      yen.node.b.peer = yen.node.c;
      yen.node.c = { };
      yen.node.isolated = { };

      # Recursive transitive reachability written in pure Nix (zero strings!)
      yen.relations.reaches = [
        (
          { X, Y }:
          {
            head = yen.relations.reaches X Y;
            pos = [ (yen.facts.node.peer X Y) ];
          }
        )
        (
          {
            X,
            Y,
            Z,
          }:
          {
            head = yen.relations.reaches X Z;
            pos = [
              (yen.relations.reaches X Y)
              (yen.facts.node.peer Y Z)
            ];
          }
        )
      ];

      # Use a 1-ary derived relation directly as an aspect's `at` selector!
      yen.relations.canReachC =
        { S }:
        {
          head = yen.relations.canReachC S;
          pos = [ (yen.relations.reaches S yen.node.c) ];
        };

      yen.aspects.routed = {
        at = yen.relations.canReachC;
        marks = "reaches-c";
      };

      # Or inline `at.rule` directly on an aspect!
      yen.aspects.direct-peer = {
        at = at.rule (
          { S, Y }:
          {
            pos = [ (yen.facts.node.peer S Y) ];
          }
        );
        marks = "has-peer";
      };
    }
  );
in
{
  yen.page.datalog-and-relations = {
    title = "Pure-Nix Datalog & Relations";
    section = yen.section.guide;
    target = "docs/datalog-and-relations.md";
    order = 40;
    summary = "Write recursive N-ary Datalog relations, aggregates, and `at.rule` selectors in pure Nix with zero strings.";
    checks = {
      eval-ok = res.ok;
      a-reaches-c = builtins.elem "has-peer" res.out.marks.a && builtins.elem "reaches-c" res.out.marks.a;
      b-reaches-c = builtins.elem "has-peer" res.out.marks.b && builtins.elem "reaches-c" res.out.marks.b;
      isolated-unmarked = !(res.out.marks ? isolated);
    };
    body = ''
      Yen embeds a Tupu-inspired stratified semi-naive Datalog engine directly in pure Nix:

      - **SCC stratification** with safety checks (`unsafe-rule`) and aggregate cycle checks (`agg-cycle`)
      - **Bound-first join planning** with early filter/negation pushdown and composite index specialization
      - **Aggregates**: `yen.datalog.{count,sum,min,max}`
      - **Well-Founded Semantics (VRS 3-valued fallback)** on unstratifiable negation cycles with verifiable certificates (`verifyCertificate`)
      - **Curried pure-Nix relations**: `yen.relations.reaches X Y` builds typed atoms with zero string parsing, and any 1-ary relation works directly as `at = yen.relations.canReachC`!
    '';
  };
}
