{
  yen,
  types,
  reduce,
  ...
}:
{
  # Data-only kind for GPU hardware: typed refs, never string tags
  yen.kinds.gpu = { };
  yen.gpu.amd = { };
  yen.gpu.nvidia = { };

  yen.kinds.machine = {
    fields = {
      gpu = types.maybe yen.kinds.gpu;
      fqdn = types.derive types.str (m: "${m.name}.example.com");
    };
    sinks.os = {
      reduce = reduce.merge;
      into.out =
        { machine, os, ... }:
        {
          os.${machine.name} = os;
        };
    };
  };

  # NixOS `host` and Darwin `mac` both inherit every field and sink from `machine`
  yen.kinds.host.extends = yen.kinds.machine;
  yen.kinds.mac.extends = yen.kinds.machine;

  yen.kinds.root.spawns = {
    host = _: yen.host;
    mac = _: yen.mac;
  };
}
