{
  yen,
  std,
  agent,
  ...
}:
let
  b = builtins;
in
{
  imports = [ std.modules.all ];

  yen.host.web.addr = "198.51.100.10";
  yen.host.db.addr = "198.51.100.20";

  yen.aspects.web-https = {
    at = yen.host.web;
    firewall.tcp = [ 443 ];
  };

  yen.aspects.db-pg = {
    at = yen.host.db;
    firewall.tcp = [ 5432 ];
  };

  # Expose a ref-typed grant allowing edits ONLY on `web`'s `firewall` sink (zero law edits).
  yen.aspects.policy = {
    at = yen.root;
    out.webGrant = agent.grants.grant {
      scopes = [ yen.host.web ];
      sinks = [ yen.kinds.machine.sinks.firewall ];
    };
  };

  yen.kinds.host.sinks.firewall.into.out =
    { host, firewall, ... }:
    {
      ports.${host.name} = b.concatMap (r: r.tcp or [ ]) firewall;
    };
}
