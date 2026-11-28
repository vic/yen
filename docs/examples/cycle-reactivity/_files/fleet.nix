{
  yen,
  types,
  reduce,
  cycle,
  ...
}:
{
  yen.kinds.host = {
    spawns.guest = yen.lib.pointing yen.kinds.guest.fields.on yen.guest;
    sinks = {
      nixos = {
        reduce = reduce.merge;
        into.out = { host, nixos, ... }: { nixos.${host.name} = nixos; };
      };
      containers = {
        reduce = reduce.merge;
        into.out = { host, containers, ... }: { containers.${host.name} = containers; };
      };
      ports = {
        reduce = reduce.set;
        into.out = { host, ports, ... }: { firewallPorts.${host.name} = ports; };
      };
    };
  };

  # Intercept any `nixos` emission inside a guest and redirect it into parent `containers.<guest>`!
  yen.kinds.guest = {
    fields.on = yen.kinds.host;
    intercept = [
      (cycle.redirect yen.kinds.host.sinks.nixos yen.kinds.host.sinks.containers (
        { guest, ... }: cfg: { ${guest.name}.config = cfg; }
      ))
    ];
  };

  yen.kinds.root.spawns.host = _: yen.host;
  yen.host.srv = { };
  yen.guest.api.on = yen.host.srv;
}
