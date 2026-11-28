{
  yen,
  types,
  reduce,
  ...
}:
{
  yen.kinds.host = {
    fields = {
      addr = types.str;
      backup = types.maybe yen.kinds.host;
    };
    sinks = {
      nixos = {
        reduce = reduce.merge;
        into.out = { host, nixos, ... }: { nixos.${host.name} = nixos; };
      };
      # Declared and emitted to, with no consumer (`into` or `allowOrphan`):
      # surfaces a non-blocking `dead-sink` warning in `result.warnings`.
      droppedFirewall.reduce = reduce.list;
    };
  };

  yen.kinds.root.spawns.host = _: yen.host;
  yen.host.web.addr = "192.0.2.10";

  yen.aspects.web-base = {
    at = yen.kinds.host;
    nixos =
      { host, ... }:
      {
        networking.hostName = host.name;
        services.openssh.enable = true;
      };
    droppedFirewall = 80;
  };
}
