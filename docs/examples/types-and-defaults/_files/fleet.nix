{
  yen,
  std,
  types,
  ...
}:
{
  imports = [ std.modules.all ];

  yen.kinds.host.fields = {
    httpsPort = types.opt types.port 443;
    fqdn = types.derive types.str (h: "${h.name}.example.com");
    extraDomains = types.opt (types.listOf types.str) [ ];
    cloudflareToken = types.secret types.str;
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
