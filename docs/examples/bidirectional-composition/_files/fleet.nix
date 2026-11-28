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
      sandbox = _: yen.sandbox;
    };
    sinks = {
      services = {
        reduce = reduce.set;
        into.out =
          { host, services, ... }:
          {
            services.${host.name} = services;
          };
      };
      userConfigs = {
        reduce = reduce.merge;
        into.out =
          { host, userConfigs, ... }:
          {
            userConfigs.${host.name} = userConfigs;
          };
      };
    };
  };

  yen.kinds.user.sinks.hm = {
    reduce = reduce.merge;
    intoParent.userConfigs =
      { user, hm, ... }:
      {
        ${user.name} = hm;
      };
  };

  # A walled kind blocks upward leaks except sinks listed in `passUp`
  yen.kinds.sandbox = {
    wall = true;
    passUp = [ yen.kinds.root.sinks.out ];
    sinks.notes = {
      reduce = reduce.set;
      into.out =
        { sandbox, notes, ... }:
        {
          sandbox.${sandbox.name} = notes;
        };
    };
  };

  yen.kinds.root.spawns.host = _: yen.host;
  yen.user.vic = { };
  yen.host.dev.users = [ yen.user.vic ];
  yen.sandbox.jail = { };
}
