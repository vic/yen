# Behavior: Aspects, `at` relational selectors, `use`/`drop`/`on`, and `result.explain`.
{
  yen,
  yenPkg,
  ...
}:
let
  d = yen.helpers.docs;
  res = yenPkg.eval ./_files;
  whyPrimary = res.explain { __aspect.path = [ "is-primary" ]; } "cluster:eu/host:db1";
in
{
  yen.page.aspects-and-selectors = {
    title = "Aspects & Selectors (`at`)";
    section = yen.section.behavior;
    target = "docs/aspects-and-selectors.md";
    order = 10;
    summary = "Target scopes with `at` combinators, compose aspects with `use`/`drop`/`on`, and inspect proofs via `result.explain`.";
    checks = {
      eval-ok = res.ok;
      db1-is-primary-and-backed-up =
        res.out.roles.db1 == [
          "backed-up"
          "primary"
        ];
      app1-is-client = res.out.roles.app1 == [ "client" ];
      explain-active = whyPrimary.active;
    };
    body = ''
      An **aspect** attaches values to every scope where its `at` selector holds.
      Every `at` expression compiles into ${d.tupu}-inspired Datalog rules, so you can match on fields, tree position, references, or other aspects.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      ${d.file ./_files/aspects.nix "modules/aspects.nix"}

      Evaluating both files activates `is-primary` and `backups` on `db1`, and `is-client` on `app1`:

      ${d.value res.out.roles}

      ## Composition keys on aspects and instances

      - **`use = [ yen.aspects.a ];`** pulls in another aspect at the same scope (deduplicated even in diamonds).
      - **`drop = [ yen.aspects.a ];`** (or `drop.subtree = [ ... ];`) suppresses an aspect on one scope or an entire subtree.
      - **`on.user = { use = [ yen.aspects.shell ]; ... };`** emits or activates aspects on matching child scopes of that kind.
      - **`result.explain aspectRef scopeId`** explains why an aspect is active or inactive on any scope.

      ## Selector combinators (`at`)

      ${d.table
        [ "Combinator" "Matches when" ]
        [
          [
            "`yen.kinds.host`, `yen.host.web`, `yen.aspects.x`"
            "Scope has that kind (or sub-kind), instance, or active aspect"
          ]
          [
            "`at.all [ ... ]`, `at.anyOf [ ... ]`, `at.not s`"
            "Boolean AND, OR, and stratified NOT"
          ]
          [
            "`yen.kinds.host.where { ... }`"
            "Schema-checked field matchers (`neq`, `gt`, `gte`, `lt`, `lte`, `oneOf`, `contains`, `nonEmpty`, `exists`, `isNull`, `matches`)"
          ]
          [
            "`at.parent s`, `at.under s`, `at.nearest K s`"
            "Parent, any ancestor, or nearest ancestor-or-self of kind `K` matches `s`"
          ]
          [
            "`at.child s`, `at.has s`, `at.sibling s`"
            "Children, some descendant, or some sibling matches `s`"
          ]
          [
            "`at.via FieldRef s`, `at.targetOf FieldRef s`, `at.self`"
            "Forward reference hop, indexed reverse-ref join, and root binding"
          ]
          [
            "`at.rule fn`, `at.pred label fn`"
            "Custom pure-Nix Datalog rule or labeled predicate escape hatch"
          ]
        ]
      }

      Next, see how emitted values are collected and reduced in [Sinks, Reducers & Forwarding](/behavior/sinks-and-reducers/).
    '';
  };
}
