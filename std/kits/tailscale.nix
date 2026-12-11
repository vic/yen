# Kit `tailscale`: generic Tailscale and Headscale mesh wiring with opt-in firewall, trusted interface, and MagicDNS hostname exports.
{ yen, ... }:
let
  b = builtins;
  machineSinks = (yen.kinds.machine or { }).sinks or { };
  sinkSlot =
    name:
    if machineSinks ? ${name} then
      yen.types.opt yen.types.sink machineSinks.${name}
    else
      yen.types.sink;
  resolvedHost =
    machine: settings:
    if settings.hostPrefix != null then
      "${settings.hostPrefix}${machine.name}"
    else if machine.addr != null then
      machine.addr
    else
      machine.name;
in
{
  yen.kits.tailscale = {
    slots = {
      nixos = sinkSlot "nixos";
      firewall = sinkSlot "firewall";
    };
    roles.peer = {
      min = 1;
      settings = {
        interface = yen.types.opt yen.types.str "tailscale0";
        port = yen.types.opt yen.types.port 41641;
        openFirewall = yen.types.opt yen.types.bool false;
        trustInterface = yen.types.opt yen.types.bool false;
        loginServer = yen.types.maybe yen.types.str;
        authKeyFile = yen.types.maybe yen.types.str;
        hostPrefix = yen.types.maybe yen.types.str;
        extraUpFlags = yen.types.opt (yen.types.listOf yen.types.str) [ ];
        enableResolved = yen.types.opt yen.types.bool false;
      };
      exports = {
        host = yen.types.str;
        interface = yen.types.str;
      };
      emit =
        {
          machine,
          settings,
          slots,
          ...
        }:
        (flags: {
          exports = {
            host = resolvedHost machine settings;
            inherit (settings) interface;
          };
          emit = [
            (yen.emit slots.firewall (
              (if settings.openFirewall then { udp = [ settings.port ]; } else { })
              // (if settings.trustInterface then { trustedInterfaces = [ settings.interface ]; } else { })
            ))
            (yen.emit slots.nixos (
              { lib, ... }:
              {
                services = {
                  tailscale = {
                    enable = lib.mkDefault true;
                    interfaceName = lib.mkDefault settings.interface;
                    port = lib.mkDefault settings.port;
                  }
                  // (if settings.authKeyFile != null then { inherit (settings) authKeyFile; } else { })
                  // (if flags != [ ] then { extraUpFlags = flags; } else { });
                }
                // (if settings.enableResolved then { resolved.enable = lib.mkDefault true; } else { });
              }
              // (
                if settings.hostPrefix != null then
                  { networking.hostName = lib.mkDefault (resolvedHost machine settings); }
                else
                  { }
              )
            ))
          ];
        })
          (
            (if settings.loginServer != null then [ "--login-server=${settings.loginServer}" ] else [ ])
            ++ settings.extraUpFlags
          );
    };
  };
}
