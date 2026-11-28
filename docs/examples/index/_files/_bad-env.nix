{ yen, ... }:
{
  yen.host.staging-api = {
    env = yen.env.staging;
    db = yen.host.pg;
  };
}
