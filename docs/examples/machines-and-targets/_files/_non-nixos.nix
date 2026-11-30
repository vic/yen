{
  yen,
  ...
}:
{
  yen.kinds.tier = { };
  yen.tier.prod = { };
  yen.tier.dev = { };

  yen.kinds.service = {
    fields = {
      tier = yen.kinds.tier;
      image = yen.types.str;
      inherit (yen.types) port;
      replicas = yen.types.opt yen.types.int 1;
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

  yen.kinds.root.spawns.service = _: yen.service;

  yen.service.api = {
    tier = yen.tier.prod;
    image = "ghcr.io/example/api:1.4";
    port = 443;
    replicas = 3;
  };

  # One aspect emits BOTH a Kubernetes Deployment AND a Terraform Security Group
  yen.aspects.deploy-service = {
    at = yen.kinds.service;
    k8s =
      { service, ... }:
      {
        apiVersion = "apps/v1";
        kind = "Deployment";
        spec = {
          inherit (service) replicas;
          template.spec.containers = [
            {
              inherit (service) name image;
              ports = [ { containerPort = service.port; } ];
            }
          ];
        };
      };
    tf =
      { service, ... }:
      {
        ingress = {
          from_port = service.port;
          to_port = service.port;
          protocol = "tcp";
        };
      };
  };

  yen.aspects.prod-tls = {
    at = yen.kinds.service.where { tier = yen.tier.prod; };
    k8s.metadata.annotations."tls.example.com/mode" = "strict";
  };

  # Same Datalog verification enforces production HA across K8s and Terraform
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
