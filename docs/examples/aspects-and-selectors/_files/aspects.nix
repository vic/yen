{
  yen,
  ...
}:
{
  yen.aspects.borg-backup = {
    nixos =
      { host, ... }:
      {
        services.borgbackup.jobs.${host.name}.enable = true;
      };
  };

  # Runs on every host unless a host opts out via `drop`.
  yen.aspects.telemetry = {
    at = yen.kinds.host;
    nixos.services.prometheus.exporters.node.enable = true;
  };

  # Reverse link: runs on any host referenced by another host's `db` field.
  yen.aspects.postgres-server = {
    at = yen.at.targetOf yen.kinds.host.fields.db yen.at.any;
    nixos.services.postgresql.enable = true;
    use = [ yen.aspects.borg-backup ];
  };

  # Forward link: runs on any host whose `db` lives in cluster `eu`.
  yen.aspects.eu-db-client = {
    at = yen.at.via yen.kinds.host.fields.db (yen.kinds.host.where { cluster = yen.cluster.eu; });
    nixos =
      { host, ... }:
      {
        environment.variables.DATABASE_HOST = host.db.addr;
      };
  };

  # Nested aspect namespace (`net.firewall`): immune to sink names like `firewall`.
  yen.aspects.net.firewall = {
    at = yen.host.db1;
    firewall.tcp = [ 5432 ];
  };
}
