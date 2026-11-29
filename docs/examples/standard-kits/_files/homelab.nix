{
  yen,
  std,
  ...
}:
{
  imports = [
    std.modules.all
    std.kits.homelab
    std.kits.postgres
  ];

  yen.host.nas.addr = "198.51.100.10";
  yen.host.box.addr = "198.51.100.20";

  # One assembly wires SSH, Borg backups, and Prometheus scraping across both hosts.
  yen.assemblies.home = yen.kits.homelab {
    hub.at = yen.host.nas;
    node.at = yen.host.box;
  };

  # Second assembly adds PostgreSQL on `nas` with explicit databases and opt-in firewall.
  yen.assemblies.app-db = yen.kits.postgres {
    server = {
      at = yen.host.nas;
      settings = {
        databases = [ "app" ];
        openFirewall = true;
      };
    };
    client.at = yen.host.box;
  };
}
