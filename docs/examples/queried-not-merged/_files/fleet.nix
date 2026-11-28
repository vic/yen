{
  yen,
  types,
  reduce,
  ...
}:
{
  yen.kinds.env.fields.tz = types.maybe types.str;

  yen.kinds.host = {
    fields = {
      env = yen.kinds.env;
      tz = types.maybe types.str;
    };
    sinks.cfg = {
      reduce = reduce.merge;
      into.out =
        { host, cfg, ... }:
        {
          cfg.${host.name} = cfg;
        };
    };
  };

  yen.kinds.root.spawns.host = _: yen.host;

  yen.env.prod.tz = "UTC";
  yen.host.api.env = yen.env.prod;
  yen.host.eu = {
    env = yen.env.prod;
    tz = "Europe/Berlin";
  };

  # Shared helper available to any module via `yen.helpers`
  yen.helpers.hostTz =
    host:
    yen.lib.cascade yen.kinds.host.fields.tz [
      host
      host.env
    ];
}
