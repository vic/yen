{
  yen,
  types,
  reduce,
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
}
