# Standard Resource Protocol (`yen.std.modules.resources`):
# Composable typed sinks for persist/cache, secrets, firewall, services, unfree/insecure,
# binary caches, raw overlays (`raw = true`), homebrew, liveLinks, and agentExtensions.
{
  yen,
  ...
}:
{
  yen.kinds.user.sinks.unfree = {
    reduce = yen.reduce.flat;
    allowOrphan = true;
    intoParent.unfree = { unfree, ... }: unfree;
  };

  yen.kinds.place.sinks = {
    persistHome = {
      reduce = yen.reduce.list;
      allowOrphan = true;
    };
    cacheHome = {
      reduce = yen.reduce.list;
      allowOrphan = true;
    };
    unfree = {
      reduce = yen.reduce.flat;
      allowOrphan = true;
    };
    insecure = {
      reduce = yen.reduce.flat;
      allowOrphan = true;
    };
    overlays = {
      raw = true;
      reduce = yen.reduce.list;
      allowOrphan = true;
    };
    liveLinks = {
      reduce = yen.reduce.merge;
      allowOrphan = true;
    };
    agentExtensions = {
      reduce = yen.reduce.list;
      allowOrphan = true;
    };
  };

  yen.kinds.machine.sinks = {
    persist = {
      reduce = yen.reduce.list;
      allowOrphan = true;
    };
    cache = {
      reduce = yen.reduce.list;
      allowOrphan = true;
    };
    caches = {
      reduce = yen.reduce.list;
      allowOrphan = true;
    };
    secrets = {
      reduce = yen.reduce.keyed (x: x.name);
      allowOrphan = true;
    };
    firewall = {
      reduce = yen.reduce.list;
      allowOrphan = true;
    };
    services = {
      reduce = yen.reduce.keyed (x: x.name);
      allowOrphan = true;
    };
    homebrew = {
      reduce = yen.reduce.merge;
      allowOrphan = true;
    };
  };

  yen.kinds.root.sinks.fleetServices = {
    reduce = yen.reduce.keyed (x: "${x.host}:${x.name}");
    allowOrphan = true;
  };
}
