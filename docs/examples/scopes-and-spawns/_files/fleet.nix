{
  yen,
  std,
  at,
  types,
  ...
}:
{
  imports = [ std.modules.all ];

  yen.kinds.env = { };
  yen.env.prod = { };
  yen.env.dev = { };

  # Operators declare which hosts they belong to instead of editing every host file.
  yen.kinds.operator.fields = {
    hosts = types.opt types.selector at.none;
    groups = types.opt (types.listOf types.str) [ "wheel" ];
  };

  yen.kinds.host = {
    fields.env = types.opt yen.kinds.env yen.env.dev;
    # Attach every operator whose `hosts` selector matches this host.
    spawns.operator = yen.lib.matching yen.kinds.operator.fields.hosts yen.operator;
    # Nested kind: each `disk.<name>` declared on a host lives under that host.
    kinds.disk.fields = {
      device = types.str;
      fsType = types.opt types.str "ext4";
    };
  };
}
