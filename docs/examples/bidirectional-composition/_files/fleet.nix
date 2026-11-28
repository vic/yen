{
  yen,
  types,
  reduce,
  ...
}:
let
  b = builtins;
in
{
  yen.kinds.host = {
    fields.users = types.opt (types.listOf yen.kinds.user) [ ];
    spawns = {
      user =
        host:
        b.listToAttrs (
          map (u: {
            inherit (u) name;
            value = u;
          }) host.users
        );
      home = yen.lib.pointing yen.kinds.home.fields.on yen.home;
    };
    sinks = {
      nixos = {
        reduce = reduce.merge;
        into.out = { host, nixos, ... }: { nixos.${host.name} = nixos; };
      };
      services = {
        reduce = reduce.set;
        into.nixos =
          { services, ... }:
          if b.elem "docker" services then { virtualisation.docker.enable = true; } else { };
      };
      userConfigs = {
        reduce = reduce.merge;
        into.out = { host, userConfigs, ... }: { embeddedHm.${host.name} = userConfigs; };
      };
    };
  };

  yen.kinds.user.sinks.hm = {
    reduce = reduce.merge;
    intoParent.userConfigs = { user, hm, ... }: { ${user.name} = hm; };
  };

  # Standalone home attached under a host: `wall = true` blocks OS leaks upward
  yen.kinds.home = {
    wall = true;
    passUp = [ yen.kinds.root.sinks.out ];
    fields.on = yen.kinds.host;
    sinks.hm = {
      reduce = reduce.merge;
      into.out = { home, hm, ... }: { standaloneHm.${home.name} = hm; };
    };
  };

  yen.kinds.root.spawns.host = _: yen.host;
  yen.user.vic = { };
  yen.host.dev.users = [ yen.user.vic ];
  yen.home."vic@dev".on = yen.host.dev;
}
