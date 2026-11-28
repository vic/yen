{
  yen,
  types,
  reduce,
  ...
}:
let
  b = builtins;
  allSecrets = {
    instances = yen.kinds.secret;
  };
  allHosts = {
    instances = yen.kinds.host;
  };
  forHost = host: b.filter (s: b.any (o: yen.lib.same o host) s.owners);
in
{
  # Unspawned data kind: every secret lists typed host refs that own it
  yen.kinds.secret.fields = {
    owners = types.listOf yen.kinds.host;
    sopsKey = types.secret types.str;
  };

  yen.kinds.host = {
    fields.sharedPkgs = types.opt types.bool false;
    sinks = {
      secretsPlan = {
        reduce = reduce.flat;
        into.out = { host, secretsPlan, ... }: { secrets.${host.name} = secretsPlan; };
      };
      pkgsRole = {
        reduce = reduce.one;
        into.out = { host, pkgsRole, ... }: { sharedPkgs.${host.name} = pkgsRole; };
      };
    };
  };

  yen.kinds.root.spawns.host = _: yen.host;

  yen.host.app1.sharedPkgs = true;
  yen.host.app2.sharedPkgs = true;
  yen.host.special = { };

  yen.secret.db-pass = {
    owners = [
      yen.host.app1
      yen.host.app2
    ];
    sopsKey = "age1-private-material";
  };

  # Deliver each secret only to its declared owners
  yen.aspects.deliver-secrets = {
    at = yen.kinds.host;
    cycle =
      { host, tree, ... }:
      {
        tree = [ allSecrets ];
        secretsPlan = map (s: s.name) (forHost host (tree.select allSecrets));
      };
  };

  # Elect the first sharedPkgs host as leader; followers reuse its evaluated `pkgs`
  yen.aspects.share-pkgs = {
    at = yen.kinds.host;
    cycle =
      { host, tree, ... }:
      (shared: {
        tree = [ allHosts ];
        pkgsRole =
          if !host.sharedPkgs || shared == [ ] then
            {
              follower = false;
              leader = host.name;
            }
          else
            {
              follower = !yen.lib.same (b.head shared) host;
              leader = (b.head shared).name;
            };
      })
        (b.filter (h: h.sharedPkgs) (tree.select allHosts));
  };

  # Datalog invariant: forbid orphan secrets with no owners
  yen.invariants.no-orphan-secret =
    { S }:
    {
      bad = S;
      pos = [
        (yen.facts.kind yen.kinds.secret S)
        (yen.facts.secret.owners S [ ])
      ];
    };
}
