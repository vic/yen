{
  yen,
  types,
  ...
}:
{
  # Step 1: check-only model next to an existing flake (zero host migration)
  yen.kinds.region = { };
  yen.region.us = { };
  yen.region.eu = { };

  yen.kinds.host.fields = {
    addr = types.str;
    region = yen.kinds.region;
    db = types.maybe yen.kinds.host;
  };

  yen.kinds.root.spawns.host = _: yen.host;

  yen.host.db = {
    addr = "192.0.2.10";
    region = yen.region.eu;
  };
  yen.host.web = {
    addr = "192.0.2.11";
    region = yen.region.eu;
    db = yen.host.db;
  };

  yen.invariants.unique-addr =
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
