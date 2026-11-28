# Datalog: Pure-Nix Datalog inspired by Tupu — `yen.relations`, `at.rule`, recursion, aggregates, WFS.
{
  yen,
  yenPkg,
  datalog,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  res = yenPkg.eval ./_files;

  # Standalone Datalog aggregate check (`datalog.count`)
  aggRes =
    datalog.solveProgram { }
      [
        {
          head = [
            "hostCount"
            { var = "E"; }
            { var = "N"; }
          ];
          pos = [
            [
              "env"
              { var = "E"; }
            ]
          ];
          neg = [ ];
          aggs = [
            (datalog.count {
              out = {
                var = "N";
              };
              pos = [
                [
                  "inEnv"
                  { var = "H"; }
                  { var = "E"; }
                ]
              ];
            })
          ];
        }
      ]
      [
        [
          "env"
          "prod"
        ]
        [
          "env"
          "dev"
        ]
        [
          "inEnv"
          "web1"
          "prod"
        ]
        [
          "inEnv"
          "web2"
          "prod"
        ]
        [
          "inEnv"
          "lab1"
          "dev"
        ]
      ];
in
{
  yen.page.relations-and-rules = {
    title = "Pure-Nix Datalog & Relations";
    section = yen.section.datalog;
    target = "docs/relations-and-rules.md";
    order = 10;
    summary = "Write recursive N-ary Datalog relations, `at.rule` selectors, and aggregates in pure Nix with zero strings.";
    checks = {
      eval-ok = res.ok;
      a-reaches-c = b.elem "has-peer" res.out.marks.a && b.elem "reaches-c" res.out.marks.a;
      b-reaches-c = b.elem "has-peer" res.out.marks.b && b.elem "reaches-c" res.out.marks.b;
      isolated-unmarked = !(res.out.marks ? isolated);
      agg-prod-is-2 = aggRes.model.holds [
        "hostCount"
        "prod"
        2
      ];
    };
    body = ''
      Yen embeds a pure-Nix Datalog solver inspired by ${d.tupu}.
      You write rules as plain Nix functions over typed `yen.facts` and curried `yen.relations`, with zero string syntax to parse or misspell.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      ${d.file ./_files/relations.nix "modules/relations.nix"}

      Evaluating both files computes transitive reachability and activates `routed` on `a` and `b` while leaving `isolated` untouched:

      ${d.value res.out.marks}

      ## Solver features

      - **Stratified semi-naive evaluation** with safety checks (`unsafe-rule`) and aggregate cycle checks (`agg-cycle`).
      - **Bound-first join planning** with wave batching and composite index specialization.
      - **Fluent comparison predicates** in `when = [ (R.lt 2) (E1.neq E2) ]` (`eq`, `neq`, `lt`, `lte`, `gt`, `gte`, `matches`, `hasInfix`, `nonEmpty`).
      - **Aggregates** via `yen.datalog.{count,sum,min,max}` (above, `count` finds `hostCount("prod", 2)`).
      - **Well-Founded Semantics (WFS)** fallback on negation cycles, surfacing ambiguous scopes in `result.undefined` instead of looping forever.

      Next, enforce fleet-wide policies and inspect proofs in [Invariants, Proofs & Certificates](/datalog/invariants-and-proofs/).
    '';
  };
}
