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
    std.kits.sshd
    std.kits.borg
    std.kits.postgres
    std.kits.wireguard
    std.kits.monitoring
    std.kits.homelab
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
in
{
  yen.page.index = {
    title = "Yen";
    section = yen.section.project;
    target = "docs/index.md";
    route = "index";
    order = 0;
    summary = "Configure NixOS, Home Manager, Kubernetes, and Terraform from one verified pure-Nix fleet.";
    frontmatter = {
      template = "splash";
      editUrl = false;
      hero = {
        title = "Configure every machine, verify the whole fleet.";
        tagline = "Stop scattering one feature across four files and catching cross-host mistakes in production. Pure Nix, zero external dependencies — powered by ${d.tupuHtml}-inspired rules and ${d.cyclejsHtml} dataflow.";
        actions = [
          {
            text = "Why Yen?";
            link = "/start/overview/";
            icon = "right-arrow";
          }
          {
            text = "Your First Fleet";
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
        && b.elem 22 kitsRes.out.ports.nas
        && b.elem 5432 kitsRes.out.ports.nas
        && b.elem 51820 kitsRes.out.ports.nas
        && b.elem "/var/lib/postgresql" kitsRes.out.persist.nas
        && b.elem 22 kitsRes.out.ports.worker
        && b.elem 51820 kitsRes.out.ports.worker;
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
    };
    body = ''
      ## About

      As a NixOS and Home Manager setup grows across laptops, servers, and cloud infrastructure, configuration drifts across files.
      Adding one database means editing host modules, firewall ports, backup jobs, and user aliases in four places.
      Worse, NixOS checks each host alone, so cross-host mistakes slip through until deployment.

      Yen puts your whole fleet in one typed Nix model with zero external dependencies.
      Features configure NixOS, nix-darwin, Home Manager, Kubernetes, and Terraform together.
      Cross-host rules check the entire fleet before anything builds.

      ## What makes Yen different

      <Features>

        <Feature icon="proof" href="/datalog/invariants-and-proofs/" title="Whole-fleet verification & Lean 4 proofs">
          Write cross-host rules in pure Nix with ${d.tupuHtml}-inspired Datalog.
          Catch duplicate IPs and staging-to-prod leaks before `nixos-rebuild` or `kubectl` ever runs.
        </Feature>

        <Feature icon="related" href="/behavior/shared-sinks/" title="Write once, wire everywhere">
          ${d.cyclejsHtml}-style sinks let one feature configure NixOS, Home Manager, `unfree`, firewall ports, or shared AI MCPs across multiple tools with zero coupling.
        </Feature>

        <Feature icon="platforms" href="/std/reusable-libraries/" title="Reusable libraries, kits & multi-target">
          Split generic modules and multi-host kits from personal hosts, and drive NixOS, macOS, Home Manager, Kubernetes, and Terraform from one inventory.
        </Feature>

        <Feature icon="law" href="/migrate/agent-governance/" title="Checked refs & safe AI staging">
          Replace fragile string tags with checked Nix references.
          Dry-run automated edits under host/sink grants and invariant protection before merging.
        </Feature>

      </Features>

      ## Where to start

      <Ladder>
        <Rung href="/start/overview/" title="Why Yen?">See how Yen solves the four biggest headaches in custom NixOS and Home Manager repos.</Rung>
        <Rung href="/start/getting-started/" title="Your first fleet">Build a NixOS and Home Manager flake in three short files with zero schema boilerplate.</Rung>
        <Rung href="/start/one-page-fleet/" title="A real multi-host fleet">Infer Postgres, firewall ports, and backups from one link, and block bad edits.</Rung>
        <Rung href="/std/reusable-libraries/" title="Reusable libraries & kits">Share generic modules and multi-host kits cleanly without leaking personal data.</Rung>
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
