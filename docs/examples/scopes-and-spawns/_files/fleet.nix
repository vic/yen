{
  yen,
  at,
  types,
  reduce,
  ...
}:
{
  yen.kinds.env = { };
  yen.env.prod = { };
  yen.env.dev = { };

  yen.kinds.host = {
    fields.env = yen.kinds.env;
    # Spawn users whose `hosts` selector matches this host
    spawns.user = yen.lib.matching yen.kinds.user.fields.hosts yen.user;
    # Nested kind: each `disk.<name>` on a host spawns under that host
    kinds.disk.fields = {
      device = types.str;
      fsType = types.opt types.str "ext4";
    };
    sinks.nixos = {
      reduce = reduce.merge;
      into.out =
        { host, nixos, ... }:
        {
          nixos.${host.name} = nixos;
        };
    };
  };

  yen.kinds.user.fields = {
    hosts = types.opt types.selector at.none;
    shell = types.opt types.str "zsh";
  };

  yen.kinds.root.spawns.host = _: yen.host;
}
