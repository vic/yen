{ yen, ... }:
{
  # Mistake: staging host pointing at the production database.
  yen.host.api-staging = {
    env = yen.env.staging;
    db = yen.host.pg;
  };
}
