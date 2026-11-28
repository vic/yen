{
  yen,
  types,
  reduce,
  ...
}:
{
  yen.kinds.service = {
    fields.after = types.opt (types.listOf yen.kinds.service) [ ];
    sinks.ports = {
      reduce = reduce.set;
      into.out =
        { service, ports, ... }:
        {
          ports.${service.name} = ports;
        };
    };
  };

  yen.kinds.root.spawns.service = _: yen.service;

  yen.service.db = { };
  yen.service.cache = { };
  yen.service.api.after = [
    yen.service.db
    yen.service.cache
  ];
  yen.service.web.after = [ yen.service.api ];

  yen.aspects.api-port = {
    at = yen.service.api;
    ports = 8080;
  };
}
