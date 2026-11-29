{
  yen,
  std,
  ...
}:
{
  imports = [ std.modules.all ];

  yen.host.web = {
    addr = "198.51.100.20";
  };

  yen.aspects.base-ssh = {
    at = yen.kinds.host;
    nixos =
      { host, ... }:
      {
        networking.hostName = host.name;
        services.openssh.enable = true;
      };
  };
}
