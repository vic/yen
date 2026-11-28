{
  yen,
  types,
  reduce,
  ...
}:
{
  yen.kinds.host = {
    fields = {
      addr = types.str;
      jumpVia = types.maybe yen.kinds.host;
    };
    sinks.sshConfig = {
      reduce = reduce.merge;
      into.out =
        { host, sshConfig, ... }:
        {
          ssh.${host.name} = sshConfig;
        };
    };
  };

  yen.kinds.root.spawns.host = _: yen.host;

  yen.host.vault.addr = "192.0.2.30";
  yen.host.bastion = {
    addr = "192.0.2.20";
    jumpVia = yen.host.vault;
  };
  yen.host.laptop = {
    addr = "192.0.2.10";
    jumpVia = yen.host.bastion;
  };
  yen.host.kiosk.addr = "192.0.2.40";
}
