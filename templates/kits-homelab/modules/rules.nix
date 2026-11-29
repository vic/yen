# Whole-fleet rules live in their own semantic file.
{ yen, ... }:
{
  # Every host must participate in the sshd kit.
  yen.invariants.every-host-has-sshd =
    { H }:
    {
      bad = H;
      pos = [ (yen.facts.kind yen.kinds.host H) ];
      neg = [ (yen.facts.has yen.kits.sshd.roles.server H) ];
    };
}
