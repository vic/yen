{
  yen,
  types,
  reduce,
  ...
}:
{
  yen.kinds.host = {
    fields.port = types.port;
    sinks.ports = {
      reduce = reduce.set;
      into.out =
        { host, ports, ... }:
        {
          ports.${host.name} = ports;
        };
    };
  };

  yen.kinds.root.spawns.host = _: yen.host;

  yen.host.web.port = 443;
  yen.host.db.port = 5432;

  yen.aspects.base = {
    at = yen.host.web;
    ports = 443;
  };
}
