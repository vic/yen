{
  yen,
  at,
  reduce,
  ...
}:
let
  b = builtins;
  allHosts = {
    instances = yen.kinds.host;
  };
in
{
  # 1. Data-only enum kind (refs, never strings)
  yen.kinds.env = { };
  yen.env.prod = { };
  yen.env.dev = { };

  # 2. Schema separate from instances and behavior
  yen.kinds.host = {
    fields = {
      env = yen.kinds.env;
      addr = yen.lib.types.str;
    };
    sinks.nixos = {
      reduce = reduce.merge;
      into.out = { host, nixos, ... }: { nixos.${host.name} = nixos; };
    };
  };
  yen.kinds.root.spawns.host = _: yen.host;

  # 3. Reusable selector helper in `yen.helpers`
  yen.helpers.isProd = yen.kinds.host.where { env = yen.env.prod; };

  # 4. Data instances
  yen.host.api = {
    env = yen.env.prod;
    addr = "192.0.2.10";
  };
  yen.host.web = {
    env = yen.env.prod;
    addr = "192.0.2.11";
  };

  # 5. Behavior using the helper and a lifted Tree Driver request (`allHosts`)
  yen.aspects.prod-hosts-file = {
    at = at.all [
      yen.kinds.host
      yen.helpers.isProd
    ];
    cycle =
      { host, tree, ... }:
      {
        tree = [ allHosts ];
        nixos.networking.extraHosts = b.concatStringsSep "\n" (
          map (h: "${h.addr} ${h.name}") (b.filter (h: !yen.lib.same h host) (tree.select allHosts))
        );
      };
  };
}
