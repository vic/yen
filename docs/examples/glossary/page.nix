# Reference: Plain-English glossary of Yen terms grounded in Nix concepts.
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
    summary = "Plain-English definitions for every Yen term, mapped to Nix concepts you already know.";
    checks = {
      has-terms = true;
    };
    body = ''
      ${d.table
        [ "Term" "Plain-English meaning" ]
        [
          [
            "**Kind**"
            "A typed record schema (`yen.kinds.host`, `yen.kinds.service`) declaring fields, sinks, and children. ${d.std.modules.all} already defines `host`, `mac`, `guest`, `user`, and `home`. See [Typed Inventory & Ref Enums](/model/kinds-and-extends/)."
          ]
          [
            "**Data kind (ref enum)**"
            "A small kind with no children (like `yen.kinds.gpu = {}; yen.gpu.nvidia = {};`) used instead of fragile string tags."
          ]
          [
            "**`extends`**"
            "Schema inheritance (`host` and `mac` both extend `machine`) so shared fields and aspects apply to both."
          ]
          [
            "**Instance**"
            "One named entry of a kind, such as `yen.host.laptop` or `yen.user.alice`."
          ]
          [
            "**Ref**"
            "A checked Nix reference (`yen.host.laptop`, `yen.gpu.nvidia`, `yen.aspects.ssh`). Typos fail at eval time with spelling suggestions."
          ]
          [
            "**Scope (placement)**"
            "One active spot in your fleet tree, such as `host:laptop` or `host:laptop/user:alice`. See [Organizing Hosts, Users & Sub-Resources](/model/scopes-and-spawns/)."
          ]
          [
            "**`spawns`**"
            "How a parent attaches child placements (e.g. `host` spawning its `users`, `guests`, or `disks`)."
          ]
          [
            "**Aspect**"
            "A self-contained feature module (`yen.aspects.<name>`) that declares where it applies (`at = ...`) and emits into sinks. An aspect without `at` is opt-in via `use`. See [Targeting Features Without `mkIf`](/behavior/aspects-and-selectors/)."
          ]
          [
            "**Sink & reducer**"
            "A typed output bucket (`nixos`, `hm`, `firewall`, `unfree`, `aiMcp`) with an explicit combine rule (`yen.reduce.modules`, `yen.reduce.keyed`, `yen.reduce.layers`, `yen.reduce.merge`). See [Custom Buckets & Merge Rules (Sinks)](/behavior/sinks-and-reducers/)."
          ]
          [
            "**Shared sink**"
            "A tool-agnostic sink (like `aiMcp` or `endpoints`) where features emit once and multiple independent tools read the result. See [Write Once, Target Multiple Tools](/behavior/shared-sinks/)."
          ]
          [
            "**`cycle` & middleware**"
            "A reactive aspect (`cycle = { tree, ... }: ...`) modeled on ${d.cyclejs} that reads fleet data or sinks, plus `yen.cycle.*` wrappers (`redirect`, `isolateSink`) to transform upstream modules without editing them. See [Reactive Fleet Patterns & Middleware (`cycle`)](/behavior/cycle-reactivity/)."
          ]
          [
            "**Wall (`wall = true`)**"
            "A boundary on a kind (like standalone `home`) that stops OS-level sinks (`nixos`) from leaking upward to a parent host, allowing only sinks listed in `passUp`. See [Host ↔ User Wiring & Walled Homes](/behavior/bidirectional-composition/)."
          ]
          [
            "**Relation & Invariant**"
            "Pure-Nix Datalog rules inspired by ${d.tupu}: `yen.relations` derives multi-hop topology (like SSH jump reachability), and `yen.invariants` blocks broken fleets before deployment. See [Whole-Fleet Rules & Lean 4 Proofs](/datalog/invariants-and-proofs/)."
          ]
          [
            "**Kit & Assembly**"
            "A reusable multi-role service blueprint (`yen.kits`) stamped onto concrete hosts (`yen.assemblies`), composable into larger stacks via `parts`. See [Building Composable Kits & Assemblies](/std/kits-and-assemblies/)."
          ]
          [
            "**Stored query**"
            "A named fleet query under `yen.queries.<name>`, runnable via `nix eval --json .#yen.ask.<name>`. See [Blast Radius, Explain & Rollout Waves](/datalog/queries-and-graphs/)."
          ]
          [
            "**Stage & Grant (`agent/`)**"
            "Dry-run evaluation of proposed edits under checked host/sink permissions and law-change protection. See [Safe AI & CI Edits (`agent/`)](/migrate/agent-governance/)."
          ]
        ]
      }
    '';
  };
}
