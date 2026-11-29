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

  # One assembly wires SSH, WireGuard mesh, Borg backups, and Prometheus scraping across both hosts.
  yen.assemblies.home = yen.kits.homelab {
    hub.at = yen.host.nas;
    node.at = yen.host.box;
  };

  # Second assembly adds PostgreSQL on `nas` and wires `box` as a client.
  yen.assemblies.app-db = yen.kits.postgres {
    server = {
      at = yen.host.nas;
      settings.database = "app";
    };
    client.at = yen.host.box;
  };
}
