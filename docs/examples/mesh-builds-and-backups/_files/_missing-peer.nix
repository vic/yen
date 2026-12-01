# A lab VPN that binds `builder` but forgets its `peers` entry.
{ yen, ... }:
{
  yen.assemblies.lab-vpn = yen.kits.wireguard {
    peer = {
      at = [
        yen.host.gw
        yen.host.builder
      ];
      settings.peers = [
        {
          machine = yen.host.gw;
          tunnelIp = "10.50.0.1/32";
          publicKey = "gw-lab-key";
        }
      ];
    };
  };
}
