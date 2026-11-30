# Kit `wireguard`: valid per-peer WireGuard mesh (explicit non-overlapping tunnelIp & publicKey, NAT-safe).
{ yen, ... }:
let
  b = builtins;
in
{
  yen.kits.wireguard.roles.peer = {
    min = 2;
    settings = {
      interface = yen.types.opt yen.types.str "wg0";
      openFirewall = yen.types.opt yen.types.bool false;
      peers = yen.types.attrsOf (
        yen.types.record {
          tunnelIp = yen.types.str;
          publicKey = yen.types.str;
          listenPort = yen.types.maybe yen.types.port;
          privateKeyFile = yen.types.maybe yen.types.str;
        }
      );
    };
    exports = {
      name = yen.types.str;
      tunnelIp = yen.types.str;
      publicKey = yen.types.str;
      endpoint = yen.types.maybe yen.types.str;
    };
    errors =
      { machine, settings, ... }:
      if !(settings.peers ? ${machine.name}) then
        "wireguard peer `${machine.name}` is missing from `settings.peers`"
      else
        [ ];
    emit =
      { machine, settings, ... }:
      (selfCfg: {
        exports = {
          inherit (machine) name;
          tunnelIp = selfCfg.tunnelIp or "";
          publicKey = selfCfg.publicKey or "";
          endpoint =
            if machine.addr != null && (selfCfg.listenPort or null) != null then
              "${machine.addr}:${toString selfCfg.listenPort}"
            else
              null;
        };
      })
        (settings.peers.${machine.name} or { });
    firewall =
      { machine, settings, ... }:
      (port: if settings.openFirewall && port != null then { udp = [ port ]; } else { }) (
        (settings.peers.${machine.name} or { }).listenPort or null
      );
    nixos =
      {
        machine,
        settings,
        peers,
        ...
      }:
      (selfCfg: {
        networking.wireguard.interfaces.${settings.interface} = {
          ips = if selfCfg ? tunnelIp then [ selfCfg.tunnelIp ] else [ ];
          peers = map (
            p:
            {
              inherit (p.exports) publicKey;
              allowedIPs = [ p.exports.tunnelIp ];
            }
            // (if p.exports.endpoint != null then { inherit (p.exports) endpoint; } else { })
          ) (b.filter (p: p.exports.name != machine.name) peers.peer.all);
        }
        // (if (selfCfg.listenPort or null) != null then { inherit (selfCfg) listenPort; } else { })
        // (
          if (selfCfg.privateKeyFile or null) != null then { inherit (selfCfg) privateKeyFile; } else { }
        );
      })
        (settings.peers.${machine.name} or { });
  };
}
