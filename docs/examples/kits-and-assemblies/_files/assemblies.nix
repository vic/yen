{ yen, ... }:
{
  yen.host.nas1.addr = "192.0.2.10";
  yen.host.nas2.addr = "192.0.2.20";
  yen.host.web.addr = "192.0.2.30";

  # Two separate assemblies of the same kit stay strictly isolated
  yen.assemblies.daily = yen.kits.backup {
    server.at = yen.host.nas1;
    client = {
      at = yen.host.web;
      settings.schedule = "02:00";
    };
  };

  yen.assemblies.offsite = yen.kits.backup {
    server.at = yen.host.nas2;
    client = {
      at = yen.host.web;
      settings.schedule = "weekly";
    };
  };
}
