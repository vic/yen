# Multi-host services composed cleanly from generic `std` kits.
{ yen, ... }:
{
  yen.assemblies.home-cluster = yen.kits.homelab {
    hub.at = yen.host.nas;
    node.at = yen.host.worker;
  };

  yen.assemblies.app-db = yen.kits.postgres {
    server = {
      at = yen.host.nas;
      settings = {
        databases = [ "homelab" ];
        openFirewall = true;
      };
    };
    client.at = yen.host.worker;
  };
}
