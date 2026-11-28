{
  yen,
  types,
  reduce,
  ...
}:
{
  yen.kinds.host = {
    fields.addr = types.str;
    sinks.nixos = {
      reduce = reduce.merge;
      into.out =
        { host, nixos, ... }:
        {
          nixos.${host.name} = nixos;
        };
    };
  };
  yen.kinds.root.spawns.host = _: yen.host;
}
