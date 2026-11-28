{ yen, ... }:
{
  # Emit into the built-in `errors` sink to block outputs fail-closed
  yen.aspects.require-backup = {
    at = yen.kinds.host.where { backup = null; };
    errors = { host, ... }: "host `${host.name}` has no backup target";
  };
}
