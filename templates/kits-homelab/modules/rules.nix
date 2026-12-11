# Whole-fleet rules live in their own semantic file.
{ yen, ... }:
{
  # Every host must participate in the sshd kit (`has` holds directly on the matched host `H`, no `_member` scope).
  yen.invariants.every-host-has-sshd =
    { H }:
    {
      bad = H;
      message = "every host must participate in the sshd kit";
      pos = [ (yen.facts.kind yen.kinds.host H) ];
      neg = [ (yen.facts.has yen.kits.sshd.roles.server H) ];
    };
}
