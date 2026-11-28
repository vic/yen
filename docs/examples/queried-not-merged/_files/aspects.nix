{
  yen,
  types,
  ...
}:
{
  # Typed aspect settings with ranked defaults and per-host overrides
  yen.aspects.acme = {
    at = yen.kinds.host;
    settings = {
      email = types.str;
      staging = types.opt types.bool false;
    };
    cfg =
      { host, settings, ... }:
      {
        tz = yen.helpers.hostTz host;
        inherit (settings) email staging;
      };
  };

  # Fleet-wide default (aspect `use`, specificity 200)
  yen.aspects.acme-default = {
    at = yen.kinds.host;
    use = [
      (yen.aspects.acme { email = "ops@example.com"; })
    ];
  };

  # Host-specific override (instance `use`, specificity 300 wins automatically)
  yen.host.eu.use = [
    (yen.aspects.acme {
      email = "eu@example.com";
      staging = true;
    })
  ];
}
