{
  yen,
  std,
  ...
}:
{
  imports = [ std.modules.all ];

  yen.kinds.host.fields = {
    httpsPort = yen.types.opt yen.types.port 443;
    fqdn = yen.types.derive yen.types.str (h: "${h.name}.example.com");
    extraDomains = yen.types.opt (yen.types.listOf yen.types.str) [ ];
    cloudflareToken = yen.types.secret yen.types.str;
  };

  yen.host.edge = {
    addr = "198.51.100.10";
    extraDomains = [ "www.example.com" ];
    cloudflareToken = "cf-live-api-token";
  };

  yen.aspects.caddy-proxy = {
    at = yen.kinds.host;
    nixos =
      { host, ... }:
      {
        services.caddy.enable = true;
        services.caddy.virtualHosts.${host.fqdn}.serverAliases = host.extraDomains;
        networking.firewall.allowedTCPPorts = [ host.httpsPort ];
      };
  };
}
