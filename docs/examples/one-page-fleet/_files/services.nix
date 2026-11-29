{
  yen,
  at,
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

  # Any host pointed to by another host's `db` field gets Postgres, port 5432, and backups.
  yen.aspects.postgres = {
    at = at.targetOf yen.kinds.host.fields.db at.any;
    nixos.services.postgresql.enable = true;
    firewall.tcp = [ 5432 ];
    use = [ yen.aspects.borg-backup ];
  };

  # Any host that has a `db` gets its database address automatically.
  yen.aspects.db-client = {
    at = yen.kinds.host.where { db = at.exists; };
    nixos =
      { host, ... }:
      {
        environment.variables.DATABASE_HOST = host.db.addr;
      };
  };

  # Whole-fleet rule: a host and its database must be in the same environment.
  yen.invariants.db-same-env =
    {
      H,
      D,
      E1,
      E2,
    }:
    {
      bad = H;
      pos = [
        (yen.facts.host.db H D)
        (yen.facts.host.env H E1)
        (yen.facts.host.env D E2)
      ];
      when = [ (E1.neq E2) ];
    };
}
