{
  yen,
  std,
  ...
}:
{
  imports = [ std.modules.all ];

  yen.kinds.env.fields.tz = yen.types.maybe yen.types.str;

  yen.kinds.host = {
    fields = {
      env = yen.types.opt yen.kinds.env yen.env.prod;
      tz = yen.types.maybe yen.types.str;
    };
    # Explicit ranked layers instead of `mkDefault` / `mkForce` battles.
    sinks.sysctl = {
      reduce = yen.reduce.layers;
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
    yen.cascade yen.kinds.host.fields.tz [
      host
      host.env
    ];
}
