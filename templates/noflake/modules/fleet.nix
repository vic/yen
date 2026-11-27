{
  std,
  yen,
  ...
}:
{
  imports = [ std.modules.all ];

  yen.user.alice.email = "alice@example.org";

  yen.host.box = {
    system = yen.system.x86_64-linux;
    users = [ yen.user.alice ];
  };

  yen.aspects.firewall-ssh = {
    at = yen.kinds.host;
    firewall.tcp = [ 22 ];
  };

  yen.kinds.host.sinks.firewall.into.out =
    { host, firewall, ... }:
    {
      ports.${host.name} = builtins.concatMap (r: r.tcp or [ ]) firewall;
    };
}
