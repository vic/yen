{
  yen,
  types,
  reduce,
  ...
}:
{
  yen.kinds.host = {
    fields.addr = types.str;
    sinks.packages = {
      reduce = reduce.set;
      into.out =
        { host, packages, ... }:
        {
          packages.${host.name} = packages;
        };
    };
  };

  yen.kinds.root.spawns.host = _: yen.host;
}
