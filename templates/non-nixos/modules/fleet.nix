# Pure non-NixOS configuration: typed service catalog with `types.record` defaults and JSON manifests.
{
  yen,
  ...
}:
{
  yen.kinds.env = { };
  yen.env.prod = { };
  yen.env.staging = { };

  yen.kinds.service = {
    fields = {
      env = yen.kinds.env;
      inherit (yen.types) port;
      replicas = yen.types.opt yen.types.int 1;
      domain = yen.types.str;
      # `types.record` automatically fills nested `opt` and `maybe` defaults.
      http = yen.types.opt (yen.types.record {
        path = yen.types.opt yen.types.str "/";
        stripPrefix = yen.types.opt yen.types.bool false;
        tls = yen.types.opt yen.types.bool true;
      }) { };
    };
    sinks = {
      routes = {
        reduce = yen.reduce.list;
        into.out =
          { service, routes, ... }:
          {
            manifests.${service.name}.routes = routes;
          };
      };
      envVars = {
        reduce = yen.reduce.deepMerge;
        into.out =
          { service, envVars, ... }:
          {
            manifests.${service.name}.env = envVars;
          };
      };
    };
  };

  yen.kinds.root.spawns.service = _: yen.service;

  yen.service.api = {
    env = yen.env.prod;
    port = 8080;
    replicas = 3;
    domain = "api.example.org";
    http = {
      path = "/v1";
      stripPrefix = true;
    };
  };

  yen.service.preview = {
    env = yen.env.staging;
    port = 8081;
    domain = "preview.example.org";
  };

  yen.aspects.http-route = {
    at = yen.kinds.service;
    routes =
      { service, ... }:
      {
        host = service.domain;
        inherit (service.http) path stripPrefix tls;
        upstream = "127.0.0.1:${toString service.port}";
      };
    envVars.LOG_FORMAT = "json";
  };

  yen.aspects.prod-hardening = {
    at = yen.kinds.service.where { env = yen.env.prod; };
    envVars = {
      LOG_LEVEL = "warn";
      STRICT_TLS = "1";
    };
  };

  # Pure-Nix Datalog invariant: production services must run at least 2 replicas.
  yen.invariants.prod-ha =
    { S, R }:
    {
      bad = S;
      message = "production services must run at least 2 replicas";
      pos = [
        (yen.facts.service.env S yen.env.prod)
        (yen.facts.service.replicas S R)
      ];
      when = [ (R.lt 2) ];
    };
}
