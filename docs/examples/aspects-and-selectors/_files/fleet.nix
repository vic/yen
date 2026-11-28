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
      addr = types.str;
      primary = types.maybe yen.kinds.host;
    };
    sinks.nixos = {
      reduce = reduce.merge;
      into.out =
        { host, nixos, ... }:
        {
          nixos.${host.name} = nixos;
        };
    };
  };

  yen.kinds.root.spawns.cluster = _: yen.cluster;

  yen.cluster.eu.prod = true;
  yen.host.db1 = {
    cluster = yen.cluster.eu;
    addr = "192.0.2.10";
  };
  yen.host.app1 = {
    cluster = yen.cluster.eu;
    addr = "192.0.2.11";
    primary = yen.host.db1;
  };
}
