{
  yen,
  types,
  reduce,
  ...
}:
{
  yen.kinds.host = {
    fields.addr = types.str;
    spawns.guest = yen.lib.pointing yen.kinds.guest.fields.on yen.guest;
    sinks = {
      containers = {
        reduce = reduce.merge;
        into.out = { host, containers, ... }: { containers.${host.name} = containers; };
      };
      knownHosts = {
        reduce = reduce.merge;
        into.out = { host, knownHosts, ... }: { mesh.${host.name} = knownHosts; };
      };
    };
  };

  yen.kinds.guest = {
    fields.on = yen.kinds.host;
    sinks.services = {
      reduce = reduce.set;
      intoParent.containers =
        { guest, services, ... }:
        {
          ${guest.name} = services;
        };
    };
  };

  yen.kinds.root.spawns.host = _: yen.host;

  yen.host.box1.addr = "192.0.2.10";
  yen.host.box2.addr = "192.0.2.11";
  yen.guest.web.on = yen.host.box1;
  yen.guest.db.on = yen.host.box1;
}
