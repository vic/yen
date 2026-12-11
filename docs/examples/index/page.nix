# Starlight splash homepage (`src/content/docs/index.mdx`), styled after Stigi.
{
  yen,
  yenPkg,
  std,
  agent,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  heroRes = yenPkg.eval ./_files/hero.nix;
  badVerify = yenPkg.eval [
    ./_files/hero.nix
    ./_files/_bad-env.nix
  ];
  kitsRes = yenPkg.eval [
    std.modules.all
    std.kits.homelab
    std.kits.postgres
    ./_files/_kits.nix
  ];
  webOnlyGrant = agent.grants.grant {
    scopes = [
      {
        __inst = {
          kind = [ "host" ];
          name = "web";
        };
      }
    ];
    sinks = [
      {
        __sink = {
          kind = [ "host" ];
          name = "firewall";
        };
      }
    ];
  };
  mcpRefused = agent.stage.stage {
    base = [ ./_files/hero.nix ];
    change = [ ./_files/_bad-agent.nix ];
    grant = webOnlyGrant;
  };
  relRes = yenPkg.eval {
    args = {
      inherit std;
    };
    modules = [
      ../getting-started/_files
      d.stdOut
    ];
  };
  sqlRes = yenPkg.eval {
    args = {
      inherit std;
    };
    modules = [
      ../sql/_files
      d.stdOut
    ];
  };
  sinksRes = yenPkg.eval {
    args = {
      inherit std;
    };
    modules = [
      ../shared-sinks/_files
      d.stdOut
    ];
  };
  libRes = yenPkg.eval {
    args = {
      inherit std;
    };
    modules = [
      ../reusable-libraries/_files
      d.stdOut
    ];
  };
  cycleRes = yenPkg.eval {
    args = {
      inherit std;
    };
    modules = [
      ../cycle-reactivity/_files
      (
        { yen, ... }:
        {
          yen.kinds.guest.sinks.firewall.into.out =
            { guest, firewall, ... }:
            {
              guestPorts.${guest.name} = b.concatMap (r: r.tcp or [ ]) firewall;
            };
        }
      )
    ];
  };
  wavesRes = yenPkg.eval {
    args = {
      inherit std;
    };
    modules = ../queries-and-graphs/_files;
  };
in
{
  yen.page.index = {
    title = "Yen";
    section = yen.section.project;
    target = "docs/index.md";
    route = "index";
    order = 0;
    summary = "Compose NixOS, Home Manager, macOS, Kubernetes, and Terraform from one verified pure-Nix fleet.";
    frontmatter = {
      template = "splash";
      editUrl = false;
      hero = {
        title = "Configure every machine, verify the whole fleet.";
        tagline = "Organize NixOS, Home Manager, macOS, Kubernetes, and Terraform by feature and verify the whole fleet before building — pure Nix powered by ${d.tupuHtml}-inspired Datalog and ${d.cyclejsHtml} dataflow.";
        actions = [
          {
            text = "Overview";
            link = "/start/overview/";
            icon = "right-arrow";
          }
          {
            text = "Getting Started";
            link = "/start/getting-started/";
            variant = "minimal";
          }
        ];
      };
    };
    checks = {
      hero-all-tabs-ok = heroRes.ok;
      hero-nixos-hm =
        heroRes.out.nixos.laptop.virtualisation.docker.enable
        && heroRes.out.hm.laptop.alice.programs.zsh.shellAliases.d == "docker";
      hero-fleet-inferred =
        heroRes.out.nixos.pg.services.postgresql.enable
        && heroRes.out.nixos.pg.services.borgbackup.jobs.pg.enable
        && heroRes.out.firewall.pg == [ 5432 ];
      hero-verify-refused =
        !badVerify.ok && b.any (v: v.invariant == "db-same-env") badVerify.check.violations;
      hero-kits-assemblies =
        kitsRes.ok
        && b.elem 5432 kitsRes.out.ports.nas
        && b.elem "/var/lib/postgresql" kitsRes.out.persist.nas
        && b.elem "/var/lib/prometheus2" kitsRes.out.persist.nas;
      hero-k8s-and-tf =
        heroRes.out.k8s.api.kind == "Deployment"
        && heroRes.out.k8s.api.spec.replicas == 3
        && heroRes.out.tf.resource.aws_security_group.api.ingress.from_port == 443;
      hero-mcp-agent-refused =
        !mcpRefused.ok
        && b.elem "grant-denied" mcpRefused.reasons
        && b.elem "law-change" mcpRefused.reasons;
      hero-lean-certificate =
        b.length heroRes.check.lean.rules == 2
        && b.length heroRes.check.lean.facts == 123
        && heroRes.check.lean.certificate.proved == [ ]
        && b.any (e: b.head e.atom == "\"bad\"") badVerify.check.lean.certificate.proved;
      hero-datalog-relations =
        relRes.ok
        && relRes.out.nixos.qa-box.users.users.alice.extraGroups == [ "docker" ]
        && !(relRes.out.nixos.qa-box.users.users ? bob);
      hero-sql =
        sqlRes.ok
        &&
          b.filter (n: sqlRes.out.nixos.${n}.environment.variables ? SQL_VAULT) (b.attrNames sqlRes.out.nixos)
          == [
            "bastion"
            "laptop"
          ];
      hero-shared-sinks =
        sinksRes.ok
        &&
          b.match ".*github-mcp-server.*" sinksRes.out.hm.laptop.alice.home.file.".claude/mcp.json".text
          != null
        &&
          b.match ".*github-mcp-server.*" sinksRes.out.hm.laptop.alice.home.file.".codex/mcp.json".text
          != null;
      hero-reusable-library =
        libRes.ok
        && libRes.out.nixos.workstation.services.openssh.ports == [ 2222 ]
        && libRes.out.hm.workstation.alice.programs.cargo.enable
        && !(libRes.out.hm.workstation ? bob);
      hero-cycle-redirect =
        cycleRes.ok
        && cycleRes.out.containers.nas.gitea.services.gitea.enable
        && cycleRes.out.guestPorts.gitea == [ 13000 ];
      hero-deploy-waves =
        wavesRes.ok
        &&
          wavesRes.ask.deployWaves { } == [
            [
              "pg"
              "redis"
            ]
            [ "api" ]
            [ "web" ]
          ];
    };
    body = ''
      ## About

      When a Nix setup spans laptops, servers, and cloud services, organizing configuration by feature instead of per host keeps every concern in one place.
      One feature can declare NixOS options, Home Manager settings, firewall rules, and backups together, while your fleet inventory stays clean typed data.

      Yen evaluates your entire fleet in one pure-Nix model with zero external dependencies.
      Cross-host rules verify the whole topology before `nixos-rebuild`, `darwin-rebuild`, or `kubectl` runs.

      ## What makes Yen different

      <Features>

        <Feature icon="proof" href="/datalog/invariants-and-proofs/" title="Whole-fleet verification & Lean 4 proofs">
          Express cross-host rules in pure Nix with ${d.tupuHtml}-inspired Datalog.
          Verify topologies across every host before deployment, with optional standalone Lean 4 certificates.
        </Feature>

        <Feature icon="related" href="/behavior/shared-sinks/" title="Write once, wire everywhere">
          ${d.cyclejsHtml}-style sinks let one feature configure NixOS, Home Manager, `unfree`, firewall ports, or shared AI MCPs across multiple tools with zero coupling.
        </Feature>

        <Feature icon="platforms" href="/std/reusable-libraries/" title="Reusable libraries, kits & multi-target">
          Separate generic modules and multi-host kits from personal hosts, and drive NixOS, macOS, Home Manager, Kubernetes, and Terraform from one model.
        </Feature>

        <Feature icon="law" href="/migrate/agent-governance/" title="Checked refs & safe AI staging">
          Use checked Nix references for every host, team, sink, and aspect.
          Dry-run automated edits under scoped host/sink grants and invariant protection before merging.
        </Feature>

      </Features>

      ## Where to start

      <Ladder>
        <Rung href="/start/overview/" title="Overview">Start with a 15-line NixOS and Home Manager example and four clear concepts.</Rung>
        <Rung href="/start/getting-started/" title="Getting started">Begin with a single-file ${d.std.modules.nixos} flake (`minimal`), then grow into multi-file user pools.</Rung>
        <Rung href="/start/one-page-fleet/" title="Growing to a multi-host fleet">Derive Postgres, firewall ports, and backups from host links and verify cross-host rules.</Rung>
        <Rung href="/std/reusable-libraries/" title="Reusable libraries & kits">Share generic modules and unopinionated multi-host kits without leaking personal data.</Rung>
      </Ladder>

      ## Explore

      <Explore />

      ## Get involved

      Yen is built in the open with zero dependencies in core, `std`, and `agent`.
      Every code example on this site is evaluated and checked in CI before deployment.

      <GetInvolved />

      ## Sponsors

      Yen is built independently by [vic](https://oeiuwq.com) as part of the open-source Nix ecosystem.
      Thank you to everyone who sponsors this work.

      <Sponsors />

      ## Frequently asked questions

      <Faq />
    '';
  };
}
