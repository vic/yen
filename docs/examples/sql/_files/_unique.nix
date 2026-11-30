{ yen, sql, ... }:
{
  # Self-JOIN with WHERE: two different hosts share one address.
  yen.invariants.unique-addr =
    {
      A,
      B,
      IP,
    }:
    sql {
      select = A;
      from = [
        (yen.facts.host.addr A IP)
        (yen.facts.host.addr B IP)
      ];
      where = [ (A.neq B) ];
    };

  # The same invariant written as a Datalog rule.
  yen.invariants.unique-ip =
    {
      A,
      B,
      IP,
    }:
    {
      bad = A;
      pos = [
        (yen.facts.host.addr A IP)
        (yen.facts.host.addr B IP)
      ];
      when = [ (A.neq B) ];
    };
}
