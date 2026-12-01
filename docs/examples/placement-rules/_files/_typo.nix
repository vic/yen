# `where` checks field names against the kind: `core` is not a host field.
{ yen, ... }:
{
  yen.aspects.many-cores.at = yen.kinds.host.where { core = yen.at.gt 16; };
}
