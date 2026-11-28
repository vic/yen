{
  yen,
  types,
  reduce,
  ...
}:
{
  yen.kinds.host = {
    fields = {
      addr = types.str;
      httpsPort = types.opt types.port 443;
      fqdn = types.derive types.str (h: "${h.name}.example.com");
      extraDomains = types.opt (types.listOf types.str) [ ];
      cloudflareToken = types.secret types.str;
    };
    sinks.nixos = {
      reduce = reduce.merge;
      into.out =
        { host, nixos, ... }:
        {
          nixos.${host.name} = nixos;
        };
    };
  };

  yen.kinds.root.spawns.host = _: yen.host;

  yen.host.edge = {
    addr = "192.0.2.10";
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
