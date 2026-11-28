{
  yen,
  types,
  reduce,
  ...
}:
{
  yen.kinds.cluster = {
    fields.prod = types.opt types.bool false;
    spawns.host = yen.lib.pointing yen.kinds.host.fields.cluster yen.host;
  };

  yen.kinds.host = {
    fields = {
      cluster = yen.kinds.cluster;
      primary = types.maybe yen.kinds.host;
    };
    sinks.roles = {
      reduce = reduce.set;
      into.out =
        { host, roles, ... }:
        {
          roles.${host.name} = roles;
        };
    };
  };

  yen.kinds.root.spawns.cluster = _: yen.cluster;

  yen.cluster.eu.prod = true;
  yen.host.db1.cluster = yen.cluster.eu;
  yen.host.app1 = {
    cluster = yen.cluster.eu;
    primary = yen.host.db1;
  };
}
