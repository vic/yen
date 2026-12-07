# Whole-fleet security invariants checked before any closure builds.
{ yen, ... }:
{
  yen.invariants.every-host-on-mesh =
    { H }:
    {
      bad = H;
      pos = [ (yen.facts.kind yen.kinds.host H) ];
      neg = [ (yen.facts.has yen.kits.tailscale.roles.peer H) ];
    };

  yen.invariants.every-host-has-deploy-user =
    { H }:
    {
      bad = H;
      pos = [ (yen.facts.kind yen.kinds.host H) ];
      neg = [ (yen.facts.has yen.kits.deploy-user.roles.target H) ];
    };

  yen.invariants.every-host-hardened =
    { H }:
    {
      bad = H;
      pos = [ (yen.facts.kind yen.kinds.host H) ];
      neg = [ (yen.facts.has yen.kits.hardening.roles.machine H) ];
    };
}
