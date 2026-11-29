{ yen, ... }:
let
  b = builtins;
  allHosts = {
    instances = yen.kinds.host;
  };
in
{
  # Guest features look just like normal NixOS aspects.
  yen.aspects.api-guest = {
    at = yen.guest.api;
    nixos.services.nginx.enable = true;
  };

  yen.aspects.pg-guest = {
    at = yen.guest.pg;
    nixos.services.postgresql.enable = true;
  };

  # Full-mesh peers: every host reads every OTHER host's IP without `nixosConfigurations` cycles.
  yen.aspects.wg-mesh = {
    at = yen.kinds.host;
    cycle =
      { host, tree, ... }:
      {
        tree = [ allHosts ];
        nixos.networking.wireguard.interfaces.wg0.peers = map (p: {
          endpoint = "${p.addr}:51820";
        }) (b.filter (h: !(yen.lib.same h host)) (tree.select allHosts));
      };
  };
}
