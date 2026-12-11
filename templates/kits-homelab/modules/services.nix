# Multi-host services composed cleanly from generic `std` kits and a single-role shorthand kit.
{ yen, ... }:
{
  # Single-role shorthand kit (`yen.kits.<name> = { settings; invariant; ... }` without `roles = { ... }`).
  yen.kits.backup-tag = {
    settings.retention = yen.types.opt yen.types.str "7d";
    invariant =
      { H }:
      {
        bad = H;
        message = "backup-tag requires a non-empty host address";
        pos = [
          (yen.facts.has yen.kits.backup-tag.roles.default H)
          (yen.facts.host.addr H "")
        ];
      };
    persist = { settings, ... }: [ "/var/backups/${settings.retention}" ];
  };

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

  yen.assemblies.nas-backups = yen.kits.backup-tag {
    at = yen.host.nas;
    settings.retention = "30d";
  };
}
