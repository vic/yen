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
    fields = {
      addr = types.str;
      users = types.opt (types.listOf yen.kinds.user) [ ];
    };
    spawns.user =
      host:
      b.listToAttrs (
        map (u: {
          inherit (u) name;
          value = u;
        }) host.users
      );
    sinks = {
      nixos = {
        reduce = reduce.merge;
        into.out = { host, nixos, ... }: { nixos.${host.name} = nixos; };
      };
      hmUsers = {
        reduce = reduce.merge;
        into.out = { host, hmUsers, ... }: { hm.${host.name} = hmUsers; };
      };
    };
  };

  yen.kinds.user = {
    fields.email = types.str;
    sinks.hm = {
      reduce = reduce.merge;
      intoParent.hmUsers = { user, hm, ... }: { ${user.name} = hm; };
    };
  };

  yen.kinds.root.spawns.host = _: yen.host;
}
