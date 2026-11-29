# Kit `sshd`: generic OpenSSH daemon wiring with zero opinionated hardening overrides.
{ types, ... }:
{
  yen.kits.sshd.roles.server = {
    min = 1;
    settings = {
      port = types.maybe types.port;
      openFirewall = types.opt types.bool false;
      settings = types.opt types.attrs { };
    };
    exports.port = types.port;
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
