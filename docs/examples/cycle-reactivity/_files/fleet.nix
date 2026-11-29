{
  yen,
  std,
  types,
  reduce,
  ...
}:
{
  imports = [ std.modules.all ];

  yen.kinds.form = { };
  yen.form = {
    server = { };
    iso = { };
  };

  yen.kinds.host = {
    fields = {
      form = types.opt yen.kinds.form yen.form.server;
      jumpVia = types.maybe yen.kinds.host;
    };
    sinks.containers = {
      reduce = reduce.merge;
      into.out =
        { host, containers, ... }:
        if containers == { } then { } else { containers.${host.name} = containers; };
    };
  };

  yen.host.nas.addr = "198.51.100.10";
  yen.host.installer.form = yen.form.iso;

  # A guest container running inside `nas`.
  yen.guest.gitea = {
    on = yen.host.nas;
    addr = "198.51.100.50";
  };

  # Standard host-style feature: writes straight to `nixos` and `firewall`.
  yen.aspects.gitea-app = {
    at = yen.guest.gitea;
    nixos.services.gitea.enable = true;
    firewall.tcp = [ 3000 ];
  };
}
