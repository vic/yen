{ yen, ... }:
{
  yen.aspects.api = {
    at = yen.host.web;
    endpoints.api.port = 8080;
    # Diamond test: both `api` and `metrics` pull in `shared-search`.
    use = [ yen.aspects.shared-search ];
  };

  yen.aspects.metrics = {
    at = yen.host.web;
    endpoints.metrics.port = 9100;
    use = [ yen.aspects.shared-search ];
  };

  yen.aspects.shared-search = {
    nixos.networking.search = [ "corp.internal" ];
    overlays = _final: _prev: { customTool = true; };
  };
}
