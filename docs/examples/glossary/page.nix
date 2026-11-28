# Reference: Glossary of core Yen terms with links to the pages that teach each one.
{ yen, ... }:
let
  d = yen.helpers.docs;
in
{
  yen.page.glossary = {
    title = "Glossary";
    section = yen.section.reference;
    target = "docs/glossary.md";
    order = 20;
    summary = "One-line definitions for every core term in Yen.";
    checks = {
      has-terms = true;
    };
    body = ''
      ${d.table
        [ "Term" "Meaning" ]
        [
          [
            "**Kind**"
            "A typed schema (`yen.kinds.<k>`) declaring fields, sinks, and child `spawns`. See [Kinds, Inheritance & Ref Enums](/model/kinds-and-extends/)."
          ]
          [
            "**Data kind**"
            "A kind with no `spawns` entry, used for checked enum refs instead of strings."
          ]
          [
            "**`extends`**"
            "Kind inheritance copying fields and sinks while enabling sub-kind matching in `at`."
          ]
          [
            "**Instance**"
            "A named value of a kind (`yen.<k>.<name>`)."
          ]
          [
            "**Ref**"
            "A typed Nix reference to a kind, instance, field, sink, aspect, kit, role, or relation."
          ]
          [
            "**Scope**"
            "One active placement of an instance in the tree, identified by its path (for example `host:web/user:alice`). See [Scopes, Spawns & Nested Kinds](/model/scopes-and-spawns/)."
          ]
          [
            "**`spawns`**"
            "Functions, `pointing`, or `matching` rules that attach child instances under a parent scope."
          ]
          [
            "**Aspect**"
            "A behavior unit (`yen.aspects.<name>`) active on scopes matching `at`, emitting values into sinks. See [Aspects & Selectors (`at`)](/behavior/aspects-and-selectors/)."
          ]
          [
            "**Sink**"
            "A typed collector on a kind (`sinks.<name>`) with a `reduce` function and optional `into`/`intoParent` forwards. See [Sinks, Reducers & Forwarding](/behavior/sinks-and-reducers/)."
          ]
          [
            "**Cycle component**"
            "An aspect function `cycle = sources: sinks` modeled on ${d.cyclejs} that reads `tree` and `sinks`. See [Reactive Fixpoint & Interception](/behavior/cycle-reactivity/)."
          ]
          [
            "**Wall**"
            "`wall = true` + `passUp` on a kind, blocking upward sink emissions across a subtree boundary. See [Bidirectional Composition & Walls](/behavior/bidirectional-composition/)."
          ]
          [
            "**Relation**"
            "A pure-Nix Datalog predicate (`yen.relations.<name>`) inspired by ${d.tupu}. See [Pure-Nix Datalog & Relations](/datalog/relations-and-rules/)."
          ]
          [
            "**Invariant**"
            "A fleet-wide Datalog rule (`yen.invariants.<name>`) that fails closed on violations. See [Invariants, Proofs & Certificates](/datalog/invariants-and-proofs/)."
          ]
          [
            "**Kit & Assembly**"
            "A reusable multi-role protocol (`yen.kits`) instantiated with concrete bindings (`yen.assemblies`). See [Kits, Parts & Assemblies](/std/kits-and-assemblies/)."
          ]
          [
            "**Stored query**"
            "A named fleet query under `yen.queries.<name>` run via `nix eval --json .#yen.ask.<name>`. See [Queries, Stored Queries & Graphs](/datalog/queries-and-graphs/)."
          ]
          [
            "**Stage & Grant**"
            "Dry-run evaluation of proposed edits under ref-typed scope/sink permissions in `agent/`. See [Agent Staging, Grants & Programs](/migrate/agent-governance/)."
          ]
        ]
      }
    '';
  };
}
