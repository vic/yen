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

  # Any host referenced by another host's `db` field receives Postgres, port 5432, and backups.
  yen.aspects.postgres = {
    at = yen.at.targetOf yen.kinds.host.fields.db yen.at.any;
    nixos.services.postgresql.enable = true;
    firewall.tcp = [ 5432 ];
    use = [ yen.aspects.borg-backup ];
  };

  # Any host with a `db` link gets its database address automatically.
  yen.aspects.db-client = {
    at = yen.kinds.host.where { db = yen.at.exists; };
    nixos =
      { host, ... }:
      {
        environment.variables.DATABASE_HOST = host.db.addr;
      };
  };
}
