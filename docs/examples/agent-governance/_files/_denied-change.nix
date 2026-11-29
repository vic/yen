{ yen, ... }:
{
  # Refused: tries to open a port on `db`, which is outside `webGrant`.
  yen.aspects.open-db = {
    at = yen.host.db;
    firewall.tcp = [ 9000 ];
  };
}
