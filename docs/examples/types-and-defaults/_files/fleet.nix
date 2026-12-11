{
  yen,
  std,
  ...
}:
let
  b = builtins;
  tlsSchema = yen.types.record {
    enable = yen.types.opt yen.types.bool true;
    hsts = yen.types.opt yen.types.bool true;
    certEmail = yen.types.maybe yen.types.str;
  };
in
{
  imports = [ std.modules.all ];

  yen.kinds.host.fields = {
    httpsPort = yen.types.opt yen.types.port 443;
    fqdn = yen.types.derive yen.types.str (h: "${h.name}.example.com");
    extraDomains = yen.types.opt (yen.types.listOf yen.types.str) [ ];
    tls = yen.types.opt tlsSchema { };
    cloudflareToken = yen.types.secret yen.types.str;
  };

  yen.host.edge = {
    addr = "198.51.100.10";
    extraDomains = [ "www.example.com" ];
    cloudflareToken = "cf-live-api-token";
    set = [
      (yen.aspects.caddy-proxy { headers = [ "X-Edge: 1" ]; })
    ];
  };

  yen.aspects.caddy-proxy = {
    at = yen.kinds.host;
    settings.headers = yen.types.combine yen.reduce.flat (
      yen.types.opt (yen.types.listOf yen.types.str) [ ]
    );
    set = [
      (yen.aspects.caddy-proxy { headers = [ "X-Base: 1" ]; })
    ];
    nixos =
      { host, settings, ... }:
      (tlsCfg: {
        services.caddy.enable = tlsCfg.enable;
        services.caddy.virtualHosts.${host.fqdn} = {
          serverAliases = host.extraDomains;
          extraConfig = ''
            # hsts=${b.toJSON tlsCfg.hsts}
            header ${b.concatStringsSep ", " settings.headers}
          '';
        };
        networking.firewall.allowedTCPPorts = [ host.httpsPort ];
      })
        (yen.types.recordWithDefaults tlsSchema host.tls);
  };
}
