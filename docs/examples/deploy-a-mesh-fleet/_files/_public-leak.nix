{ yen, ... }:
{
  yen.aspects.accidental-public-port = {
    at = yen.host.db;
    firewall.tcp = [ 5432 ];
  };
}
