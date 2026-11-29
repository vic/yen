{ yen, ... }:
{
  # Mix Yen's `host` data with NixOS's `pkgs` and `lib` in ONE function — zero `specialArgs`!
  yen.aspects.web-tools = {
    at = yen.kinds.host;
    nixos =
      {
        host,
        pkgs,
        lib,
        ...
      }:
      {
        networking.hostName = lib.mkDefault host.name;
        environment.variables.HOST_ADDR = host.addr;
        environment.systemPackages = [ pkgs.curl ];
      };
  };
}
