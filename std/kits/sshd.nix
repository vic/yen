# Kit `sshd`: generic OpenSSH daemon wiring with zero opinionated hardening overrides.
{ yen, ... }:
let
  machineSinks = (yen.kinds.machine or { }).sinks or { };
  sinkSlot =
    name:
    if machineSinks ? ${name} then
      yen.types.opt yen.types.sink machineSinks.${name}
    else
      yen.types.sink;
in
{
  yen.kits.sshd = {
    slots = {
      nixos = sinkSlot "nixos";
      firewall = sinkSlot "firewall";
    };
    roles.server = {
      min = 1;
      settings = {
        port = yen.types.maybe yen.types.port;
        openFirewall = yen.types.opt yen.types.bool false;
        settings = yen.types.opt yen.types.attrs { };
      };
      exports.port = yen.types.port;
      emit =
        { settings, slots, ... }:
        {
          exports.port = if settings.port != null then settings.port else 22;
          emit = [
            (yen.emit slots.firewall (
              if settings.openFirewall then
                { tcp = [ (if settings.port != null then settings.port else 22) ]; }
              else
                { }
            ))
            (yen.emit slots.nixos (
              { lib, ... }:
              {
                services.openssh = {
                  enable = lib.mkDefault true;
                }
                // (if settings.port != null then { ports = [ settings.port ]; } else { })
                // (if settings.settings != { } then { inherit (settings) settings; } else { });
              }
            ))
          ];
        };
    };
  };
}
