# Behavior: Cycle.js reactive fixpoint (`sources -> sinks`, Tree Driver, `yen.cycle.*` middleware).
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
  yen.page.cycle-reactivity = {
    title = "Reactive Fixpoint & Interception";
    section = yen.section.behavior;
    target = "docs/cycle-reactivity.md";
    order = 30;
    summary = "Write aspects as `sources -> sinks` components and intercept tree requests and sink emissions with `yen.cycle`.";
    checks = {
      eval-ok = res.ok;
      port-shifted = res.out.ports.web == [ 9080 ];
      audit-recorded = res.out.audit.web == [ "observed:8080" ];
    };
    body = ''
      Yen borrows its dataflow model from ${d.cyclejs}.
      Every aspect is a pure function `sources -> sinks` running inside one lazy fixpoint.
      Data flows **outward through sinks** and **inward through read-only sources** (`scope`, ancestor kinds, `sinks`, `settings`, and `tree`).

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      Here, `app` emits `sources.host.port`, while `wrap` intercepts that outgoing stream to record an audit log and shift the port by `+1000`:

      ${d.file ./_files/middleware.nix "modules/middleware.nix"}

      Evaluating both files produces:

      ${d.value res.out}

      ## Reading the tree explicitly (`tree.select`)

      To query other scopes (children, siblings, or all instances of a kind), declare requests in the `tree` key.
      Then read the answers through `sources.tree.select`:

      ${d.nix ''
        cycle = { tree, ... }: {
          tree = [ { instances = yen.kinds.host; } ];
          knownHosts = map (h: h.name) (tree.select { instances = yen.kinds.host; });
        };
      ''}

      Every tree read is recorded in `result.graph.reads`, so `result.impact` tracks cross-host dependencies accurately.

      ## Built-in ${d.cyclejs} middleware (`yen.cycle`)

      ${d.table
        [ "Combinator" "What it intercepts" ]
        [
          [
            "`cycle.wrap { before?; after?; afterWith?; boundary?; }`"
            "Transform incoming sources, outgoing sinks, or upward kind boundaries"
          ]
          [
            "`cycle.compose [ m1 m2 ... ]`"
            "Compose middlewares outer-to-inner"
          ]
          [
            "`cycle.interceptTree { onRequest?; onResponse?; }`"
            "Rewrite or filter Tree Driver requests and responses"
          ]
          [
            "`cycle.isolateSource` / `cycle.isolateSink`"
            "Transform one incoming source or one outgoing sink"
          ]
          [
            "`cycle.redirect fromSink toSink fn`"
            "Reroute emissions from one sink to another"
          ]
          [
            "`cycle.filterSink sinkRef pred`"
            "Drop sink emissions that fail a predicate"
          ]
          [
            "`cycle.wall [ SinkRef ... ]` / `cycle.onBoundary fn`"
            "Control which sinks may cross a kind boundary upward"
          ]
        ]
      }

      Next, see how parents and children talk in both directions in [Bidirectional Composition & Walls](/behavior/bidirectional-composition/).
    '';
  };
}
