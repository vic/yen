{ yen, ... }:
{
  yen.host.api = {
    env = yen.env.lab;
    db = yen.host.db;
  };
}
