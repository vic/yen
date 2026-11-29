# Whole-fleet policy lives in its own semantic file.
{ yen, ... }:
{
  # Every host and its database must belong to the same environment.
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
