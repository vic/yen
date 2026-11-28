{
  yen,
  reduce,
  ...
}:
{
  yen.kinds.host.sinks.nixos.reduce = reduce.modules;
  yen.kinds.root.spawns.host = _: yen.host;
  yen.host.laptop = { };

  yen.aspects.ssh = {
    at = yen.kinds.host;
    nixos.services.openssh.enable = true;
  };
}
