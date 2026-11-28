{
  yen,
  cycle,
  ...
}:
let
  b = builtins;
  firstPort = p: b.head (if b.isList p then p else [ p ]);
in
{
  yen.aspects.app = {
    at = yen.kinds.host;
    # Middleware composes outer-to-inner around the component
    wrap = cycle.compose [
      (cycle.isolateSink yen.kinds.host.sinks.ports (_: p: p + 1000))
      (cycle.wrap {
        afterWith =
          _: sinks:
          if sinks ? ports then
            sinks // { audit = "observed:${toString (firstPort sinks.ports)}"; }
          else
            sinks;
      })
    ];
    # Cycle component: sources -> sinks
    cycle = sources: {
      ports = sources.host.port;
    };
  };
}
