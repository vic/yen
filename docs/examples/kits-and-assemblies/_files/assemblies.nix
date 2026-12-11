{ yen, ... }:
{
  yen.host.nas1.addr = "198.51.100.10";
  yen.host.nas2.addr = "198.51.100.20";
  yen.host.web.addr = "198.51.100.30";

  # Assembly 1: managed backup + SSH to `nas1` (composed via `parts`).
  yen.assemblies.daily = yen.kits.managed-backup {
    vault.at = yen.host.nas1;
    node.at = yen.host.web;
  };

  # Assembly 2: a completely isolated second backup assembly targeting `nas2` weekly!
  yen.assemblies.offsite = yen.kits.backup {
    server.at = yen.host.nas2;
    client = {
      at = yen.host.web;
      settings.schedule = "weekly";
    };
  };

  # Assembly 3: single-role shorthand kit with `.bind { ... }` slot binding!
  yen.assemblies.web-motd = yen.kits.motd.bind {
    nixos = yen.kinds.machine.sinks.nixos;
  } { at = yen.host.web; };
}
