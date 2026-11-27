# Guide: Non-NixOS targets (JSON service manifests, Kubernetes, Terranix, NVF — zero OS coupling).
{
  yen,
  yenPkg,
  ...
}:
let
  res = yenPkg.eval (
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

      yen.kinds.app = {
        fields = {
          tier = yen.kinds.tier;
          inherit (types) port;
        };
        sinks.manifest = {
          reduce = reduce.merge;
          into.out =
            { app, manifest, ... }:
            {
              apps.${app.name} = manifest;
            };
        };
      };
      yen.kinds.root.spawns.app = _: yen.app;

      yen.app.api = {
        tier = yen.tier.prod;
        port = 8080;
      };

      yen.aspects.base = {
        at = yen.kinds.app;
        manifest = { app, ... }: { inherit (app) port; };
      };
      yen.aspects.prod-tls = {
        at = yen.kinds.app.where { tier = yen.tier.prod; };
        manifest.tls = true;
      };
    }
  );
in
{
  yen.page.non-nixos-targets = {
    title = "Non-NixOS Targets";
    section = yen.section.guide;
    target = "docs/non-nixos-targets.md";
    order = 120;
    summary = "Use Yen to generate JSON, Kubernetes, Terraform, Caddy, or agent configs with zero NixOS dependency.";
    checks = {
      eval-ok = res.ok;
      api-manifest =
        res.out.apps.api == {
          port = 8080;
          tls = true;
        };
    };
    body = ''
      The Yen core engine has zero knowledge of NixOS, Home Manager, or `nixpkgs`.
      Any domain — cloud infrastructure, Kubernetes manifests, reverse proxy configs, AI agent workspaces, or documentation sites — can declare its own kinds, sinks, and Datalog invariants cleanly.
    '';
  };
}
