{
  yen,
  types,
  reduce,
  ...
}:
{
  yen.kinds.host = {
    sinks = {
      ports = {
        reduce = reduce.set;
        of = types.port;
        into.out =
          { host, ports, ... }:
          {
            ports.${host.name} = ports;
          };
      };
      tuning = {
        reduce = reduce.layers;
        into.out =
          { host, tuning, ... }:
          {
            tuning.${host.name} = tuning;
          };
      };
      overlays = {
        raw = true; # Pass functions verbatim instead of filling args
        reduce = reduce.list;
        into.out =
          { host, overlays, ... }:
          {
            overlayCount.${host.name} = builtins.length overlays;
          };
      };
    };
  };

  yen.kinds.root.spawns.host = _: yen.host;
  yen.host.web = { };
}
