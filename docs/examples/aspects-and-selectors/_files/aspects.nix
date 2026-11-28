{
  yen,
  at,
  ...
}:
{
  # Reverse-ref join: any host pointed to as `primary` by a prod host gets Postgres + Borg
  yen.aspects.postgres-primary = {
    at = at.all [
      yen.kinds.host
      (at.targetOf yen.kinds.host.fields.primary (at.under (yen.kinds.cluster.where { prod = true; })))
    ];
    nixos.services.postgresql.enable = true;
    use = [ yen.aspects.pg-backups ];
  };

  # Forward-ref hop: any host pointing at a `primary` gets its DATABASE_HOST automatically
  yen.aspects.db-client = {
    at = at.via yen.kinds.host.fields.primary yen.kinds.host;
    nixos =
      { host, ... }:
      {
        environment.variables.DATABASE_HOST = host.primary.addr;
      };
  };

  # Pulled in by `use` above, no `at` needed of its own
  yen.aspects.pg-backups.nixos.services.borgbackup.jobs.pg.enable = true;
}
