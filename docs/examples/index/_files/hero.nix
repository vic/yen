# Verifies all 4 landing hero tabs (`nixos+hm`, `fleet`, `verify`, `k8s+tf`).
{
  yen,
  ...
}:
let
  b = builtins;
in
{
  yen.kinds.env = { };
  yen.env.prod = { };
  yen.env.staging = { };

  yen.kinds.host = {
    fields = {
      env = yen.types.opt yen.kinds.env yen.env.prod;
      db = yen.types.maybe yen.kinds.host;
      users = yen.types.opt (yen.types.listOf yen.kinds.user) [ ];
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
        reduce = yen.reduce.merge;
        into.out = { host, nixos, ... }: { nixos.${host.name} = nixos; };
      };
      firewall = {
        reduce = yen.reduce.flat;
        into.out = { host, firewall, ... }: { firewall.${host.name} = firewall; };
      };
      hmUsers = {
        reduce = yen.reduce.merge;
        into.out = { host, hmUsers, ... }: { hm.${host.name} = hmUsers; };
      };
    };
  };

  yen.kinds.user.sinks.hm = {
    reduce = yen.reduce.merge;
    intoParent.hmUsers = { user, hm, ... }: { ${user.name} = hm; };
  };

  yen.kinds.tier = { };
  yen.tier.prod = { };

  yen.kinds.service = {
    fields = {
      tier = yen.kinds.tier;
      image = yen.types.str;
      replicas = yen.types.int;
      inherit (yen.types) port;
    };
    sinks = {
      k8s = {
        reduce = yen.reduce.merge;
        into.out = { service, k8s, ... }: { k8s.${service.name} = k8s; };
      };
      tf = {
        reduce = yen.reduce.merge;
        into.out = { service, tf, ... }: { tf.resource.aws_security_group.${service.name} = tf; };
      };
    };
  };

  yen.kinds.root.spawns = {
    host = _: yen.host;
    service = _: yen.service;
  };

  yen.user.alice = { };
  yen.host.laptop.users = [ yen.user.alice ];
  yen.host.pg.env = yen.env.prod;
  yen.host.web = {
    env = yen.env.prod;
    db = yen.host.pg;
  };

  yen.service.api = {
    tier = yen.tier.prod;
    image = "ghcr.io/example/api:1.4";
    replicas = 3;
    port = 443;
  };

  # Tab 1: One feature configures NixOS AND Home Manager together
  yen.aspects.dev-docker = {
    at = yen.host.laptop;
    nixos =
      { host, ... }:
      {
        virtualisation.docker.enable = true;
        networking.hostName = host.name;
      };
    on.user.hm.programs.zsh.shellAliases.d = "docker";
  };

  # Tab 2: Pointing web.db at pg infers PostgreSQL, firewall & backups
  yen.aspects.postgres = {
    at = yen.at.targetOf yen.kinds.host.fields.db yen.at.any;
    nixos.services.postgresql.enable = true;
    firewall = [ 5432 ];
    use = [ yen.aspects.borg-backup ];
  };
  yen.aspects.borg-backup.nixos.services.borgbackup.jobs.pg.enable = true;

  # Tab 3: Cross-host Datalog verification
  yen.invariants.db-same-env =
    {
      H,
      D,
      E1,
      E2,
    }:
    {
      bad = H;
      pos = [
        (yen.facts.host.db H D)
        (yen.facts.host.env H E1)
        (yen.facts.host.env D E2)
      ];
      when = [ (E1.neq E2) ];
    };

  # Tab 4: Beyond NixOS -> Kubernetes Deployment + Terraform Security Group
  yen.aspects.deploy-api = {
    at = yen.kinds.service;
    k8s =
      { service, ... }:
      {
        apiVersion = "apps/v1";
        kind = "Deployment";
        spec = {
          inherit (service) replicas;
          template.spec.containers = [ { inherit (service) image; } ];
        };
      };
    tf = { service, ... }: { ingress.from_port = service.port; };
  };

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
