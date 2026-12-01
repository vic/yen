# Kit `wireguard`: valid per-peer WireGuard mesh (explicit non-overlapping tunnelIp & publicKey, NAT-safe).
# `settings.peers` names each machine by ref (`machine = yen.host.nas`), never by a host-name string.
{ yen, ... }:
let
  b = builtins;
  # The `peers` entries of this machine: exactly one when the binding is valid.
  # `listOf` checks each record but fills no `maybe` defaults, so fill them here.
  own =
    machine: settings:
    map (
      p:
      {
        listenPort = null;
        privateKeyFile = null;
      }
      // p
    ) (b.filter (p: yen.same machine p.machine) settings.peers);
in
{
  yen.kits.wireguard.roles.peer = {
    min = 2;
    settings = {
      interface = yen.types.opt yen.types.str "wg0";
      openFirewall = yen.types.opt yen.types.bool false;
      peers = yen.types.listOf (
        yen.types.record {
          machine = yen.kinds.machine;
          tunnelIp = yen.types.str;
          publicKey = yen.types.str;
          listenPort = yen.types.maybe yen.types.port;
          privateKeyFile = yen.types.maybe yen.types.str;
        }
      );
    };
    exports = {
      tunnelIp = yen.types.str;
      publicKey = yen.types.str;
      endpoint = yen.types.maybe yen.types.str;
    };
    errors =
      { machine, settings, ... }:
      if b.length (own machine settings) != 1 then
        "wireguard peer `${machine.name}` needs exactly one `settings.peers` entry with `machine` set to it"
      else
        [ ];
    # A machine with no own entry emits no exports; the engine then reports the missing exports too.
    emit =
      { machine, settings, ... }:
      b.foldl' (_: p: {
        exports = {
          inherit (p) tunnelIp publicKey;
          endpoint =
            if machine.addr != null && p.listenPort != null then
              "${machine.addr}:${toString p.listenPort}"
            else
              null;
        };
      }) { } (own machine settings);
    firewall =
      { machine, settings, ... }:
      b.foldl' (
        _: p: if settings.openFirewall && p.listenPort != null then { udp = [ p.listenPort ]; } else { }
      ) { } (own machine settings);
    nixos =
      {
        machine,
        settings,
        peers,
        ...
      }:
      b.foldl' (_: p: {
        networking.wireguard.interfaces.${settings.interface} = {
          ips = [ p.tunnelIp ];
          peers = map (
            o:
            {
              inherit (o.exports) publicKey;
              allowedIPs = [ o.exports.tunnelIp ];
            }
            // (if o.exports.endpoint != null then { inherit (o.exports) endpoint; } else { })
          ) (b.filter (o: !(yen.same o.scope p.machine)) peers.peer.all);
        }
        // (if p.listenPort != null then { inherit (p) listenPort; } else { })
        // (if p.privateKeyFile != null then { inherit (p) privateKeyFile; } else { });
      }) { } (own machine settings);
  };
}
