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
    spawns.user =
      host:
      b.listToAttrs (
        map (u: {
          inherit (u) name;
          value = u;
        }) host.users
      );
    sinks = {
      firewall = {
        reduce = reduce.set;
        into.out = { host, firewall, ... }: { firewall.${host.name} = firewall; };
      };
      hm = {
        reduce = reduce.merge;
        into.out = { host, hm, ... }: { hm.${host.name} = hm; };
      };
    };
  };

  yen.kinds.user.sinks.hm = {
    reduce = reduce.merge;
    intoParent.hm = { user, hm, ... }: { ${user.name} = hm; };
  };

  yen.kinds.root.spawns.host = _: yen.host;

  yen.user.tux = { };
  yen.host.igloo.users = [ yen.user.tux ];
}
