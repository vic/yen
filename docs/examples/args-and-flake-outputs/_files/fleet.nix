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
      reduce = reduce.modules;
      into.out =
        { host, nixos, ... }:
        {
          modules.${host.name} = nixos;
        };
    };
  };

  yen.kinds.root.spawns.host = _: yen.host;
  yen.host.web.addr = "192.0.2.10";

  # Custom root flake shape reading lazily from `out`
  yen.flake =
    { out, ... }:
    {
      hostNames = builtins.attrNames out.modules;
      inherit (out) modules;
    };
}
