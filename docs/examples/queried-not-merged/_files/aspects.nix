{
  yen,
  ...
}:
{
  yen.aspects.acme = {
    at = yen.kinds.host;
    settings = {
      email = yen.types.str;
      staging = yen.types.opt yen.types.bool false;
    };
    nixos =
      { host, settings, ... }:
      {
        time.timeZone = yen.helpers.hostTz host;
        security.acme.defaults = {
          inherit (settings) email;
          server = if settings.staging then "staging" else "prod";
        };
      };
  };

  # Fleet default (rank 10 sysctl baseline + aspect-level ACME email).
  yen.aspects.prod-defaults = {
    at = yen.kinds.host;
    set = [ (yen.aspects.acme { email = "ops@example.com"; }) ];
    sysctl = {
      rank = 10;
      set."vm.swappiness" = 60;
    };
  };

  # Host-specific override wins cleanly over fleet defaults.
  yen.host.eu.use = [
    (yen.aspects.acme {
      email = "eu@example.com";
      staging = true;
    })
  ];

  yen.aspects.eu-tuning = {
    at = yen.host.eu;
    sysctl = {
      rank = 50;
      set."vm.swappiness" = 10;
    };
  };
}
