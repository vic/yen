# Guide: Cycle.js reactive fixpoint (`sources -> sinks`, `yen.cycle.*` interception).
{
  yen,
  yenPkg,
  ...
}:
let
  b = builtins;
  res = yenPkg.eval (
    {
      yen,
      types,
      reduce,
      cycle,
      ...
    }:
    {
      yen.kinds.host = {
        fields.port = types.port;
        sinks = {
          ports = {
            reduce = reduce.set;
            into.out =
              { host, ports, ... }:
              {
                ports.${host.name} = ports;
              };
          };
          audit = {
            reduce = reduce.list;
            into.out =
              { host, audit, ... }:
              {
                audit.${host.name} = audit;
              };
          };
        };
      };
      yen.kinds.root.spawns.host = _: yen.host;
      yen.host.web.port = 8080;

      # A Cycle.js component reads `sources.tree` & `sources.sinks` and returns sink emissions!
      yen.aspects.app = {
        at = yen.kinds.host;
        wrap = cycle.compose [
          # Intercept outgoing emissions on `ports`: shift +1000
          (cycle.isolateSink yen.kinds.host.sinks.ports (_: p: p + 1000))
          # Redirect a copy to `audit` sink using `wrap.afterWith`
          (cycle.wrap {
            afterWith =
              sources: sinks:
              if sinks ? ports then
                sinks
                // {
                  audit = "observed:${
                    toString (b.head (if b.isList sinks.ports then sinks.ports else [ sinks.ports ]))
                  }";
                }
              else
                sinks;
          })
        ];
        cycle = sources: {
          ports = sources.host.port;
        };
      };
    }
  );
in
{
  yen.page.cycle-reactivity = {
    title = "Cycle.js Reactivity & Interception";
    section = yen.section.guide;
    target = "docs/cycle-reactivity.md";
    order = 50;
    summary = "Compose aspects as `sources -> sinks` components and intercept requests, responses, and sinks with `yen.cycle`.";
    checks = {
      eval-ok = res.ok;
      port-intercepted = res.out.ports.web == [ 9080 ];
      audit-recorded = res.out.audit.web == [ "observed:8080" ];
    };
    body = ''
      In Yen, data flows **outward via sinks** and **inward via sources** in a single lazy fixpoint:

      - Every aspect can provide declarative sink attributes, a Cycle.js component `cycle = sources: sinks`, or both.
      - **`sources.tree`** provides the Tree Driver (`self`, `parent`, `ancestors`, `children`, `siblings`, `request`) for reading topology data.
      - **`sources.sinks`** exposes the reduced values of sibling and ancestor sinks (enabling bidirectional reactive composition without circular boilerplate).
      - **`yen.cycle`** provides first-class Cycle.js middleware:
        - `cycle.wrap { before?; after?; afterWith?; boundary?; }`
        - `cycle.compose [ m1 m2 ... ]`
        - `cycle.interceptTree { onRequest?; onResponse?; }`
        - `cycle.isolateSource` / `cycle.isolateSink`
        - `cycle.redirect` / `cycle.filterSink`
        - `cycle.wall` / `cycle.onBoundary`
    '';
  };
}
