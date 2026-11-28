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
      osConfig.reduce = reduce.maybe;
      sys = {
        reduce = reduce.set;
        into.out = { host, sys, ... }: { sys.${host.name} = sys; };
      };
      embeddedHm = {
        reduce = reduce.merge;
        into.out = { host, embeddedHm, ... }: { embeddedHm.${host.name} = embeddedHm; };
      };
    };
  };

  yen.kinds.user.sinks.hm = {
    reduce = reduce.merge;
    intoParent.embeddedHm = { user, hm, ... }: { ${user.name} = hm; };
  };

  # Standalone home attached under a host: walled so OS sinks never leak up,
  # while still able to read its parent host's `osConfig` sink!
  yen.kinds.home = {
    wall = true;
    passUp = [ yen.kinds.root.sinks.out ];
    fields = {
      user = yen.kinds.user;
      on = yen.kinds.host;
    };
    sinks.hm = {
      reduce = reduce.merge;
      into.out = { home, hm, ... }: { standaloneHm.${home.name} = hm; };
    };
  };

  yen.kinds.root.spawns.host = _: yen.host;

  yen.user.alice = { };
  yen.host.desk.users = [ yen.user.alice ];
  yen.home."alice@desk" = {
    user = yen.user.alice;
    on = yen.host.desk;
  };
}
