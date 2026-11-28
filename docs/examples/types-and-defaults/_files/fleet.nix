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
      port = types.opt types.port 443;
      note = types.maybe types.str;
      fqdn = types.derive types.str (h: "${h.name}.example.com");
      tags = types.opt (types.listOf types.str) [ ];
      apiToken = types.secret types.str;
    };
    sinks.info = {
      reduce = reduce.one;
      into.out =
        { host, info, ... }:
        {
          hosts.${host.name} = info;
        };
    };
  };

  yen.kinds.root.spawns.host = _: yen.host;

  yen.host.web = {
    addr = "192.0.2.10";
    tags = [ "edge" ];
    apiToken = "super-secret-token";
  };

  yen.aspects.describe = {
    at = yen.kinds.host;
    info =
      { host, ... }:
      {
        inherit (host) fqdn port tags;
      };
  };
}
