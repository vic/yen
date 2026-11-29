{
  yen,
  std,
  types,
  ...
}:
{
  imports = [ std.modules.all ];

  # Declare startup / deployment dependencies between hosts.
  yen.kinds.host.fields.after = types.opt (types.listOf yen.kinds.host) [ ];

  yen.host.pg.addr = "198.51.100.10";
  yen.host.redis.addr = "198.51.100.11";

  yen.host.api = {
    addr = "198.51.100.20";
    after = [
      yen.host.pg
      yen.host.redis
    ];
  };

  yen.host.web = {
    addr = "198.51.100.30";
    after = [ yen.host.api ];
  };

  yen.aspects.web-edge = {
    at = yen.host.web;
    firewall.tcp = [
      80
      443
    ];
  };
}
