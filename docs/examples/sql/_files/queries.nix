{
  yen,
  ...
}:
{
  # JOIN: `from` lists rows; a variable shared by two rows joins them (`Y` below).
  # Recursive: `route` reads itself, like `WITH RECURSIVE`.
  yen.relations.route = [
    (
      { X, Y }:
      yen.sql {
        select = yen.relations.route X Y;
        from = [ (yen.facts.host.jumpVia X Y) ];
      }
    )
    (
      {
        X,
        Y,
        Z,
      }:
      yen.sql {
        select = yen.relations.route X Z;
        from = [
          (yen.relations.route X Y)
          (yen.facts.host.jumpVia Y Z)
        ];
      }
    )
  ];

  # The same relation written as a Datalog rule.
  yen.relations.reaches = [
    (
      { X, Y }:
      {
        head = yen.relations.reaches X Y;
        pos = [ (yen.facts.host.jumpVia X Y) ];
      }
    )
    (
      {
        X,
        Y,
        Z,
      }:
      {
        head = yen.relations.reaches X Z;
        pos = [
          (yen.relations.reaches X Y)
          (yen.facts.host.jumpVia Y Z)
        ];
      }
    )
  ];

  yen.relations.reachesVault =
    { S }:
    {
      head = yen.relations.reachesVault S;
      pos = [ (yen.relations.reaches S yen.host.vault) ];
    };

  # NOT EXISTS: hosts that have an address but no `jumpVia` hop.
  yen.relations.lastHop =
    { S, A }:
    yen.sql {
      select = yen.relations.lastHop S;
      from = [ (yen.facts.host.addr S A) ];
      notExists = [ (yen.facts.host.jumpVia.set S) ];
    };

  yen.relations.endpoint =
    { S, A }:
    {
      head = yen.relations.endpoint S;
      pos = [ (yen.facts.host.addr S A) ];
      neg = [ (yen.facts.host.jumpVia.set S) ];
    };

  # Each aspect marks the hosts its selector picks, so the page can compare SQL and Datalog.
  # SQL right in `at`: every host with a route to `vault`, however many hops.
  yen.aspects.sql-vault.at = yen.at.rule (
    { S }:
    yen.sql {
      select = S;
      from = [ (yen.relations.route S yen.host.vault) ];
    }
  );
  yen.aspects.sql-vault.nixos.environment.variables.SQL_VAULT = "1";
  yen.aspects.datalog-vault.at = yen.relations.reachesVault;
  yen.aspects.datalog-vault.nixos.environment.variables.DATALOG_VAULT = "1";

  yen.aspects.sql-last-hop.at = yen.relations.lastHop;
  yen.aspects.sql-last-hop.nixos.environment.variables.SQL_LAST_HOP = "1";
  yen.aspects.datalog-last-hop.at = yen.relations.endpoint;
  yen.aspects.datalog-last-hop.nixos.environment.variables.DATALOG_LAST_HOP = "1";

  # `yen.at.rule` takes an SQL query too: `select` names the scope that matches.
  yen.aspects.sql-jumper.at = yen.at.rule (
    { H, Y }:
    yen.sql {
      select = H;
      from = [ (yen.facts.host.jumpVia H Y) ];
    }
  );
  yen.aspects.sql-jumper.nixos.environment.variables.SQL_JUMPER = "1";
  yen.aspects.datalog-jumper.at = yen.at.rule (
    { S, Y }:
    {
      scope = S;
      pos = [ (yen.facts.host.jumpVia S Y) ];
    }
  );
  yen.aspects.datalog-jumper.nixos.environment.variables.DATALOG_JUMPER = "1";
}
