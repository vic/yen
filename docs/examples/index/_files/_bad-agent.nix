# Verifies the `agent.mcp` hero tab: unauthorized change touching `pg` AND altering `invariants`.
{ yen, ... }:
{
  yen.aspects.open-pg = {
    at = yen.host.pg;
    firewall = [ 5432 ];
  };
  yen.invariants.relax-db-env =
    { H }:
    {
      bad = H;
      pos = [ ];
    };
}
