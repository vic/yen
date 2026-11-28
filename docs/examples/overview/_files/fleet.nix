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
  # 1. Kinds declare typed fields, sinks, and child spawns
  yen.kinds.host = {
    fields.users = types.opt (types.listOf yen.kinds.user) [ ];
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

  yen.kinds.user.sinks.hm = {
    reduce = reduce.merge;
    intoParent.hmUsers = { user, hm, ... }: { ${user.name} = hm; };
  };

  yen.kinds.root.spawns.host = _: yen.host;

  # 2. Instances hold your machines and users
  yen.user.alice = { };
  yen.host.laptop.users = [ yen.user.alice ];
  yen.host.server = { };
}
