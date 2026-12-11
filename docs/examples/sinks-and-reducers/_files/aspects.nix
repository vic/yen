{ yen, ... }:
{
  yen.aspects.api = {
    at = yen.host.web;
    endpoints.api.port = 8080;
    deepConfig = {
      tls.minVersion = "1.3";
      corsOrigins = [ "https://app.example.org" ];
    };
    # Diamond test: both `api` and `metrics` pull in `shared-search`.
    use = [ yen.aspects.shared-search ];
  };

  yen.aspects.metrics = {
    at = yen.host.web;
    endpoints.metrics.port = 9100;
    deepConfig = {
      tls.alpn = [ "h2" ];
      corsOrigins = [ "https://metrics.example.org" ];
    };
    use = [ yen.aspects.shared-search ];
  };

  yen.aspects.workstation-demo = {
    at = yen.host.laptop;
    deepConfig.corsOrigins = [ "http://localhost:3000" ];
  };

  yen.aspects.web-banner = {
    at = yen.host.web;
    banner = yen.lit ({ hostName, ... }: "Welcome to ${hostName}");
  };

  # Child scope reads `parent` from `sources` and forwards upward via `intoParent`.
  yen.aspects.alice-endpoint = {
    at = yen.user.alice;
    userTag = { parent, ... }: if parent.name == "web" then 7070 else 7071;
  };

  yen.aspects.shared-search = {
    nixos.networking.search = [ "corp.internal" ];
    overlays = _final: _prev: { customTool = true; };
  };
}
