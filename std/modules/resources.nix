# Standard Resource Protocol (`yen.std.modules.resources`):
# Composable typed sinks for persist/cache, secrets, firewall, services, unfree/insecure,
# binary caches, raw overlays (`raw = true`), homebrew, liveLinks, and agentExtensions.
{
  yen,
  reduce,
  ...
}:
{
  yen.kinds.user.sinks.unfree = {
    reduce = reduce.flat;
    allowOrphan = true;
    intoParent.unfree = { unfree, ... }: unfree;
  };

  yen.kinds.place.sinks = {
    persistHome = {
      reduce = reduce.list;
      allowOrphan = true;
    };
    cacheHome = {
      reduce = reduce.list;
      allowOrphan = true;
    };
    unfree = {
      reduce = reduce.flat;
      allowOrphan = true;
    };
    insecure = {
      reduce = reduce.flat;
      allowOrphan = true;
    };
    overlays = {
      raw = true;
      reduce = reduce.list;
      allowOrphan = true;
    };
    liveLinks = {
      reduce = reduce.merge;
      allowOrphan = true;
    };
    agentExtensions = {
      reduce = reduce.list;
      allowOrphan = true;
    };
  };

  yen.kinds.machine.sinks = {
    persist = {
      reduce = reduce.list;
      allowOrphan = true;
    };
    cache = {
      reduce = reduce.list;
      allowOrphan = true;
    };
    caches = {
      reduce = reduce.list;
      allowOrphan = true;
    };
    secrets = {
      reduce = reduce.keyed (x: x.name);
      allowOrphan = true;
    };
    firewall = {
      reduce = reduce.list;
      allowOrphan = true;
    };
    services = {
      reduce = reduce.keyed (x: x.name);
      allowOrphan = true;
    };
    homebrew = {
      reduce = reduce.merge;
      allowOrphan = true;
    };
  };

  yen.kinds.root.sinks.fleetServices = {
    reduce = reduce.keyed (x: "${x.host}:${x.name}");
    allowOrphan = true;
  };
}
