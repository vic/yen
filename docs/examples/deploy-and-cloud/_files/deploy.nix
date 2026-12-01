# Two web hosts deployed with colmena, a Kubernetes app, its cloud DNS, and the flake inputs they need.
{
  inputs,
  yen,
  std,
  ...
}:
let
  b = builtins;
in
{
  imports = [ std.modules.all ];

  yen.host.web1.addr = "203.0.113.11";
  yen.host.web2.addr = "203.0.113.12";
  yen.aspects.nginx = {
    at = yen.kinds.host;
    nixos.services.nginx.enable = true;
  };

  # Each host is a NixOS configuration and a colmena node, from the same `nixos` sink.
  yen.kinds.host.sinks.nixos.into.out =
    args:
    std.lib.nixos {
      from = yen.kinds.host.sinks.nixos;
      builder = inputs.nixpkgs.lib.nixosSystem;
    } args
    // std.lib.colmena {
      from = yen.kinds.host.sinks.nixos;
      nodeSpecialArgs.deployment.targetHost = args.host.addr;
    } args;

  # The hive settings are fleet-wide, so the fleet sets them once.
  yen.aspects.colmena-hive = {
    at = yen.root;
    out.colmena.meta.nixpkgs = inputs.nixpkgs;
  };

  # An app that runs on Kubernetes, with a DNS record in the cloud.
  yen.kinds.app = {
    fields = {
      image = yen.types.str;
      domain = yen.types.str;
    };
    sinks = {
      k8s = {
        reduce = yen.reduce.modules;
        into.out = std.lib.k8s {
          from = yen.kinds.app.sinks.k8s;
          builder = inputs.nixidy.lib.mkEnv;
          pkgs = system: inputs.nixpkgs.legacyPackages.${system};
        };
      };
      terraform = {
        reduce = yen.reduce.modules;
        into.out = std.lib.terranix {
          from = yen.kinds.app.sinks.terraform;
          builder = inputs.terranix.lib.terranixConfiguration;
          pkgs = system: inputs.nixpkgs.legacyPackages.${system};
        };
      };
    };
  };
  yen.kinds.root.spawns.app = _: yen.app;
  yen.app.shop = {
    image = "ghcr.io/example/shop:3.1";
    domain = "shop.example.com";
  };
  yen.aspects.app-deployment = {
    at = yen.kinds.app;
    k8s =
      { app, ... }:
      {
        applications.${app.name}.resources.deployments.${app.name}.spec.template.spec.containers = [
          {
            inherit (app) name image;
          }
        ];
      };
    terraform =
      { app, ... }:
      {
        resource.cloudflare_record.${app.name} = {
          name = app.domain;
          type = "CNAME";
          content = "lb.example.com";
        };
      };
  };

  # Aspects say which flake inputs they need; one writer renders them.
  yen.kinds.root.sinks.flakeInputs = {
    reduce = yen.reduce.list;
    into.out = std.lib.flakeFile {
      from = yen.kinds.root.sinks.flakeInputs;
      writer = entries: { flakeInputs = b.foldl' (acc: e: acc // e) { } entries; };
    };
  };
  yen.aspects.needs-colmena = {
    at = yen.root;
    flakeInputs.colmena.url = "github:zhaofengli/colmena";
  };
  yen.aspects.needs-k8s-and-terraform = {
    at = yen.root;
    flakeInputs = {
      nixidy.url = "github:arnarg/nixidy";
      terranix.url = "github:terranix/terranix";
    };
  };
}
