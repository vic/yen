{
  yen,
  types,
  reduce,
  ...
}:
{
  yen.kinds.env.fields.domain = types.str;

  yen.kinds.host = {
    fields = {
      env = yen.kinds.env;
      db = types.maybe yen.kinds.host;
      fqdn = types.derive types.str (h: "${h.name}.${h.env.domain}");
    };
    sinks.services = {
      reduce = reduce.set;
      into.out =
        { host, services, ... }:
        {
          hosts.${host.name} = {
            inherit (host) fqdn;
            inherit services;
          };
        };
    };
  };

  yen.kinds.root.spawns.host = _: yen.host;
}
