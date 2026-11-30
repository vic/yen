{
  yen,
  ...
}:
{
  # Each rule names a relation by a string, so each one is refused with `not-a-literal`.
  yen.relations.byString =
    { X }:
    yen.sql {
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
    yen.sql {
      select = H;
      from = [ (yen.facts.host.addr H "198.51.100.10") ];
      where = [
        [
          "web"
          H
        ]
      ];
    };

  yen.aspects.by-string.at = yen.at.rule (
    { S }:
    yen.sql {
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
