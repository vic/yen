# Behavior: Sinks, all 11 built-in reducers, forwarding (`into`/`intoParent`), and `raw`/`many`/`lit`/`emit`.
{
  yen,
  yenPkg,
  ...
}:
let
  d = yen.helpers.docs;
  res = yenPkg.eval ./_files;
in
{
  yen.page.sinks-and-reducers = {
    title = "Sinks, Reducers & Forwarding";
    section = yen.section.behavior;
    target = "docs/sinks-and-reducers.md";
    order = 20;
    summary = "Collect aspect emissions with 11 typed reducers, forward between sinks with `into`/`intoParent`, and keep raw functions with `raw = true`.";
    checks = {
      eval-ok = res.ok;
      ports-set =
        res.out.ports.web == [
          22
          443
        ];
      layers-merged = res.out.tuning.web.workers == 8 && res.out.tuning.web.tls;
      raw-overlay-kept = res.out.overlayCount.web == 1;
    };
    body = ''
      When an aspect emits a key like `ports = 443;`, Yen routes that element upward to the nearest ancestor-or-self scope that declares `sinks.ports`.
      The sink validates every element against `of` and runs `reduce`.
      It then forwards the reduced value through `into.<sink>` (same scope or upward) or `intoParent.<sink>` (strictly upward).

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      ${d.file ./_files/aspects.nix "modules/aspects.nix"}

      Inspect the reduced firewall ports, tuning layers, and overlay count from your flake:

      ${d.sh ''
        nix eval .#ports
        nix eval .#tuning
      ''}

      ${d.output "nix eval .#ports + .#tuning + .#overlayCount" res.out}

      ## Built-in reducers (`reduce`)

      ${d.table
        [ "Reducer" "Behavior" ]
        [
          [
            "`list`, `set`, `flat`"
            "Collect a list, deduplicate by value/ref identity, or flatten emitted lists"
          ]
          [
            "`one`, `maybe`, `last`"
            "Require exactly 1 element, at most 1 element, or keep the last in deterministic order"
          ]
          [
            "`merge`"
            "Deep-merge attrsets and return `merge-conflict` on conflicting leaves"
          ]
          [
            "`keyed keyFn`"
            "Merge entries by key and return `key-conflict` on duplicate keys"
          ]
          [
            "`layers`"
            "Merge `{ rank; set; }` layers where higher rank wins and equal-rank clashes error"
          ]
          [
            "`elements`"
            "Keep full provenance records `{ from; aspect; origin; value; }`"
          ]
          [
            "`modules`"
            "Wrap each module with a deterministic `key` so diamond imports deduplicate in `evalModules`"
          ]
        ]
      }

      ## Emission helpers & flags

      - **`yen.lib.many [ a b ]`** emits multiple separate elements into one sink.
      - **`raw = true`** (on a sink) or **`yen.lib.lit fn`** (on an emission) preserves functions verbatim without Yen arg-filling.
      - **`yen.lib.emit SinkRef val`** emits dynamically to a sink by reference.
      - **`allowOrphan = true`** opts a sink out of orphan errors when emitted on scopes without a matching ancestor receiver.

      Next, see how aspects read sources and intercept sinks in [Reactive Fixpoint & Interception](/behavior/cycle-reactivity/).
    '';
  };
}
