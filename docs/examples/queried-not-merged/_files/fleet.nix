{
  yen,
  std,
  types,
  reduce,
  ...
}:
{
  imports = [ std.modules.all ];

  yen.kinds.env.fields.tz = types.maybe types.str;

  yen.kinds.host = {
    fields = {
      env = types.opt yen.kinds.env yen.env.prod;
      tz = types.maybe types.str;
    };
    # Explicit ranked layers instead of `mkDefault` / `mkForce` battles.
    sinks.sysctl = {
      reduce = reduce.layers;
      into.nixos = { sysctl, ... }: { boot.kernel.sysctl = sysctl; };
    };
  };

  yen.env.prod.tz = "UTC";
  yen.host.api.env = yen.env.prod;
  yen.host.eu = {
    env = yen.env.prod;
    tz = "Europe/Berlin";
  };

  # Shared helper available to any module via `yen.helpers`.
  yen.helpers.hostTz =
    host:
    yen.lib.cascade yen.kinds.host.fields.tz [
      host
      host.env
    ];
}
