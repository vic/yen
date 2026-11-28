{
  yen,
  at,
  types,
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
    fields.env = yen.kinds.env;
    sinks.peerCount = {
      reduce = reduce.one;
      into.out = { host, peerCount, ... }: { peerCount.${host.name} = peerCount; };
    };
  };
  yen.kinds.root.spawns.host = _: yen.host;

  # 3. Reusable selector helper in `yen.helpers`
  yen.helpers.isProd = yen.kinds.host.where { env = yen.env.prod; };

  # 4. Data instances
  yen.host.api.env = yen.env.prod;
  yen.host.web.env = yen.env.prod;

  # 5. Behavior using the helper and a lifted Tree Driver request (`allHosts`)
  yen.aspects.count-peers = {
    at = at.all [
      yen.kinds.host
      yen.helpers.isProd
    ];
    cycle =
      { host, tree, ... }:
      {
        tree = [ allHosts ];
        peerCount = b.length (b.filter (h: !yen.lib.same h host) (tree.select allHosts));
      };
  };
}
