{
  yen,
  at,
  sql,
  ...
}:
{
  # Each rule names a relation by a string, so each one is refused with `not-a-literal`.
  yen.relations.byString =
    { X }:
    sql {
      select = yen.relations.byString X;
      from = [
        [
          "web"
          X
        ]
      ];
    };

  yen.invariants.by-string =
    { H }:
    sql {
      select = H;
      from = [ (yen.facts.host.addr H "198.51.100.10") ];
      where = [
        [
          "web"
          H
        ]
      ];
    };

  yen.aspects.by-string.at = at.rule (
    { S }:
    sql {
      select = S;
      notExists = [
        [
          "web"
          S
        ]
      ];
    }
  );
}
