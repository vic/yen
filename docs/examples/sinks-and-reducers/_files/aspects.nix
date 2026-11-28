{ yen, ... }:
{
  yen.aspects.base = {
    at = yen.kinds.host;
    # Emit multiple elements into one sink
    ports = yen.lib.many [
      22
      443
    ];
    tuning = {
      rank = 10;
      set = {
        workers = 2;
        tls = true;
      };
    };
    overlays = final: prev: { };
  };

  yen.aspects.web-tuning = {
    at = yen.host.web;
    # Higher rank overrides `workers` while keeping `tls = true`
    tuning = {
      rank = 50;
      set.workers = 8;
    };
  };
}
