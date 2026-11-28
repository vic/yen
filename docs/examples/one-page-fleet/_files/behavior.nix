{
  yen,
  at,
  ...
}:
{
  # Every host gets openssh
  yen.aspects.base = {
    at = yen.kinds.host;
    services = "openssh";
  };

  # Any host referenced as another host's `db` automatically runs postgres
  yen.aspects.postgres = {
    at = at.targetOf yen.kinds.host.fields.db at.any;
    services = "postgresql";
  };

  # Cross-host Datalog invariant: a host and its database must share an env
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
