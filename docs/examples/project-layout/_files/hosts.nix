{ yen, ... }:
{
  yen.host.node1.addr = "192.0.2.20";
  yen.aspects.base = {
    at = yen.kinds.host;
    nixos =
      { host, ... }:
      {
        networking.hostName = host.name;
        services.openssh.enable = true;
      };
  };
}
