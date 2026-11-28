{
  yen,
  types,
  reduce,
  ...
}:
{
  yen.kinds.tier = { };
  yen.tier.prod = { };
  yen.tier.dev = { };

  yen.kinds.service = {
    fields = {
      tier = yen.kinds.tier;
      image = types.str;
      replicas = types.opt types.int 1;
    };
    sinks.manifest = {
      reduce = reduce.merge;
      into.out =
        { service, manifest, ... }:
        {
          manifests.${service.name} = manifest;
        };
    };
  };

  yen.kinds.root.spawns.service = _: yen.service;

  yen.service.api = {
    tier = yen.tier.prod;
    image = "ghcr.io/example/api:1.2";
    replicas = 3;
  };

  yen.aspects.base-spec = {
    at = yen.kinds.service;
    manifest =
      { service, ... }:
      {
        inherit (service) image replicas;
      };
  };

  yen.aspects.prod-tls = {
    at = yen.kinds.service.where { tier = yen.tier.prod; };
    manifest.env.STRICT_TLS = "1";
  };

  # Pure-Nix Datalog invariant: production services need at least 2 replicas
  yen.invariants.prod-ha =
    { S, R }:
    {
      bad = S;
      pos = [
        (yen.facts.service.tier S yen.tier.prod)
        (yen.facts.service.replicas S R)
      ];
      when = [ (R.lt 2) ];
    };
}
