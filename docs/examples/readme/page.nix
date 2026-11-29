# Generates root `README.md` directly from the docs Yen fleet.
{
  yen,
  yenPkg,
  std,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  demo = yenPkg.eval {
    args = {
      inherit std;
    };
    modules = [
      ./_files
      d.stdOut
      (
        { yen, ... }:
        {
          yen.kinds.host.sinks.firewall.into.out =
            { host, firewall, ... }:
            if firewall == [ ] then
              { }
            else
              { firewall.${host.name} = b.concatMap (r: r.tcp or [ ]) firewall; };
        }
      )
    ];
  };
in
{
  yen.page.readme = {
    title = "Yen";
    section = yen.section.project;
    target = "README.md";
    readmeOnly = true;
    order = 1;
    summary = "Compose NixOS, Home Manager, macOS, Kubernetes, and Terraform from one verified pure-Nix fleet.";
    checks = {
      demo-ok = demo.ok;
      pg-got-postgres-and-port =
        demo.out.nixos.pg.services.postgresql.enable && demo.out.firewall.pg == [ 5432 ];
      web-got-docker-and-hm-alias =
        demo.out.nixos.web.virtualisation.docker.enable
        && demo.out.hm.web.alice.programs.zsh.shellAliases.d == "docker";
    };
    body = ''
# Yen

> Compose NixOS, Home Manager, macOS, Kubernetes, and Terraform from one verified pure-Nix fleet.

**Yen** is a pure-Nix configuration and verification framework with zero external dependencies.
Describe your machines, users, and services once as typed Nix data.
Compose small self-contained feature modules for NixOS, Home Manager, macOS, Kubernetes, Terraform, or custom tools, and verify the whole fleet before building.

[Documentation](https://yen.oeiuwq.com/) · [cert verification](https://yen.oeiuwq.com/datalog/invariants-and-proofs/) ·  [yen std kits](https://yen.oeiuwq.com/std/standard-kits/) · [Templates](https://yen.oeiuwq.com/start/templates/) · [vic/vix on yen](https://github.com/vic/vix/tree/yen) · [Sponsor vic](https://github.com/sponsors/vic)

<a href="https://yen.oeiuwq.com"><img width="1742" height="690" alt="image" src="https://github.com/user-attachments/assets/1b28adc2-e972-4e74-9fb5-566915dd4288" /></a>
    '';
  };
}
