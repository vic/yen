# Kit `sshd`: generic OpenSSH daemon wiring with zero opinionated hardening overrides.
{ yen, ... }:
{
  yen.kits.sshd.roles.server = {
    min = 1;
    settings = {
      port = yen.types.maybe yen.types.port;
      openFirewall = yen.types.opt yen.types.bool false;
      settings = yen.types.opt yen.types.attrs { };
    };
    exports.port = yen.types.port;
    emit =
      { settings, ... }:
      {
        exports.port = if settings.port != null then settings.port else 22;
      };
    firewall =
      { settings, ... }:
      if settings.openFirewall then
        { tcp = [ (if settings.port != null then settings.port else 22) ]; }
      else
        { };
    nixos =
      { settings, lib, ... }:
      {
        services.openssh = {
          enable = lib.mkDefault true;
        }
        // (if settings.port != null then { ports = [ settings.port ]; } else { })
        // (if settings.settings != { } then { inherit (settings) settings; } else { });
      };
  };
}
