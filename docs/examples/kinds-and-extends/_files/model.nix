{
  yen,
  types,
  reduce,
  ...
}:
{
  # Data-only kind for GPU types (unspawned): refs, never strings
  yen.kinds.gpu = { };
  yen.gpu.amd = { };
  yen.gpu.nvidia = { };

  yen.kinds.machine = {
    fields = {
      gpu = types.maybe yen.kinds.gpu;
      label = types.derive types.str (m: "node-${m.name}");
    };
    sinks.tags = {
      reduce = reduce.set;
      into.out =
        { machine, tags, ... }:
        {
          tags.${machine.name} = tags;
        };
    };
  };

  # Sub-kinds inherit every field and sink from `machine`
  yen.kinds.host.extends = yen.kinds.machine;
  yen.kinds.mac.extends = yen.kinds.machine;

  yen.kinds.root.spawns = {
    host = _: yen.host;
    mac = _: yen.mac;
  };
}
