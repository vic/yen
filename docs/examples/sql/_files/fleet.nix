{
  yen,
  std,
  types,
  ...
}:
{
  imports = [ std.modules.all ];

  yen.kinds.host.fields.jumpVia = types.maybe yen.kinds.host;

  yen.host.vault.addr = "198.51.100.30";

  yen.host.bastion = {
    addr = "198.51.100.20";
    jumpVia = yen.host.vault;
  };

  yen.host.laptop = {
    addr = "198.51.100.10";
    jumpVia = yen.host.bastion;
  };

  yen.host.isolated.addr = "198.51.100.40";
}
