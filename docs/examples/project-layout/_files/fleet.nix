{
  yen,
  types,
  reduce,
  ...
}:
{
  yen.kinds.host = {
    fields.addr = types.str;
    sinks.tags = {
      reduce = reduce.set;
      into.out =
        { host, tags, ... }:
        {
          tags.${host.name} = tags;
        };
    };
  };
  yen.kinds.root.spawns.host = _: yen.host;
}
