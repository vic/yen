{
  yen,
  std,
  ...
}:
{
  imports = [ std.modules.all ];

  yen.kinds.env = { };
  yen.env.prod = { };
  yen.env.dev = { };

  # Operators declare which hosts they belong to instead of editing every host file.
  yen.kinds.operator.fields = {
    hosts = yen.types.opt yen.types.selector yen.at.none;
    groups = yen.types.opt (yen.types.listOf yen.types.str) [ "wheel" ];
  };

  yen.kinds.host = {
    fields.env = yen.types.opt yen.kinds.env yen.env.dev;
    # Attach every operator whose `hosts` selector matches this host.
    spawns.operator = yen.matching yen.kinds.operator.fields.hosts yen.operator;
    # Nested kind: each `disk.<name>` declared on a host lives under that host.
    kinds.disk.fields = {
      device = yen.types.str;
      fsType = yen.types.opt yen.types.str "ext4";
    };
  };
}
