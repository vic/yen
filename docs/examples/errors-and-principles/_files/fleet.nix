{
  yen,
  std,
  types,
  reduce,
  ...
}:
{
  imports = [ std.modules.all ];

  # Unwired sink (no `into` and no `allowOrphan = true`): emitting to it triggers `dead-sink`.
  yen.kinds.host = {
    fields.backup = types.maybe yen.kinds.host;
    sinks.droppedFirewall.reduce = reduce.set;
  };

  yen.host.web.addr = "198.51.100.10";

  yen.aspects.web-base = {
    at = yen.host.web;
    nixos.services.nginx.enable = true;
    droppedFirewall = 80;
  };
}
