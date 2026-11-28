{
  yen,
  types,
  reduce,
  ...
}:
{
  # Data-only kind for roles: typed refs, never string tags
  yen.kinds.role = { };
  yen.role.web = { };
  yen.role.db = { };

  yen.kinds.host = {
    fields = {
      role = yen.kinds.role;
      inherit (types) port;
    };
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

  yen.host.edge = {
    role = yen.role.web;
    port = 443;
  };
  yen.host.pg = {
    role = yen.role.db;
    port = 5432;
  };

  # `at` compiles straight into a Datalog rule
  yen.aspects.expose = {
    at = yen.kinds.host.where { role = yen.role.web; };
    ports = { host, ... }: host.port;
  };
}
