{ yen, ... }:
{
  yen.aspects.db-leak = {
    at = yen.host.db;
    ports = 5432;
  };
}
