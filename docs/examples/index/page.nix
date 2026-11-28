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
        tagline = "One pure-Nix model powered by ${d.tupuHtml}-inspired Datalog and ${d.cyclejsHtml} reactivity for NixOS, Home Manager, Kubernetes, and Terraform.";
        actions = [
          {
            text = "Getting Started";
            link = "/start/getting-started/";
            icon = "right-arrow";
          }
          {
            text = "A Fleet on One Page";
            link = "/start/one-page-fleet/";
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

        <Feature icon="proof" href="/datalog/invariants-and-proofs/" title='${d.tupuHtml}-inspired fleet verification'>
          Write whole-fleet rules in pure Nix with no string syntax.
          Broken topologies fail closed before `nixos-rebuild` or `kubectl` ever runs.
        </Feature>

        <Feature icon="related" href="/behavior/bidirectional-composition/" title='${d.cyclejsHtml} reactive sinks'>
          Users request host services upward and react to host state downward.
          Standalone homes stay walled so OS settings never leak across boundaries.
        </Feature>

        <Feature icon="platforms" href="/std/machines-and-targets/" title="NixOS, Home Manager and beyond">
          Drive NixOS hosts, macOS machines, Home Manager profiles, Kubernetes Deployments, and Terraform JSON from one shared inventory.
        </Feature>

        <Feature icon="law" href="/migrate/agent-governance/" title="Typed refs and safe agent staging">
          Replace fragile string tags with checked Nix references.
          Stage automated edits under capability grants and trust floors before merging.
        </Feature>

      </Features>

      ## Where to start

      <Ladder>
        <Rung href="/start/overview/" title="Overview">See how Yen replaces `mkIf` and `specialArgs` with four plain words.</Rung>
        <Rung href="/start/getting-started/" title="Getting started">Configure a NixOS host and Home Manager user in three short files.</Rung>
        <Rung href="/start/one-page-fleet/" title="A fleet on one page">Wire services from host refs, verify cross-host rules, and block bad edits.</Rung>
        <Rung href="/std/machines-and-targets/" title="Beyond NixOS and Home Manager">Generate Darwin, Kubernetes, and Terraform outputs from the same fleet.</Rung>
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
