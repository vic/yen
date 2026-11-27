# Kit `wireguard`: real WireGuard mesh exchanging endpoints & keys across `peers.peer.all`.
{ types, ... }:
let
  b = builtins;
in
{
  yen.kits.wireguard.roles.peer = {
    min = 2;
    settings = {
      interface = types.opt types.str "wg0";
      listenPort = types.opt types.port 51820;
      subnetPrefix = types.opt types.str "10.99.0";
      publicKey = types.opt types.str "";
    };
    exports = {
      addr = types.str;
      inherit (types) port;
      publicKey = types.str;
      name = types.str;
    };
    emit = { machine, settings, ... }: {
      exports = {
        inherit (machine) addr;
        port = settings.listenPort;
        publicKey = if settings.publicKey != "" then settings.publicKey else "pub-${machine.name}";
        inherit (machine) name;
      };
    };
    firewall = { settings, ... }: {
      udp = [ settings.listenPort ];
    };
    nixos =
      {
        machine,
        settings,
        peers,
        ...
      }:
      {
        networking.wireguard.interfaces.${settings.interface} = {
          inherit (settings) listenPort;
          peers = map (p: {
            inherit (p.exports) publicKey;
            endpoint = "${p.exports.addr}:${toString p.exports.port}";
            allowedIPs = [ "${settings.subnetPrefix}.0/24" ];
          }) (b.filter (p: p.exports.name != machine.name) peers.peer.all);
        };
      };
  };
}
