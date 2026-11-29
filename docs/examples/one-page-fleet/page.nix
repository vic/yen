# Start: A real multi-host fleet — reverse-ref service inference, cross-host rule, and blocked edit.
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
  outWiring =
    { yen, ... }:
    {
      yen.kinds.host.sinks.firewall.into.out =
        { host, firewall, ... }:
        if firewall == [ ] then
          { }
        else
          { firewall.${host.name} = b.concatMap (r: r.tcp or [ ]) firewall; };
    };
  res = yenPkg.eval {
    args = {
      inherit std;
    };
    modules = [
      ./_files
      d.stdOut
      outWiring
    ];
  };
  staged = agent.stage.stage {
    args = {
      inherit std;
    };
    base = [ ./_files ];
    change = [ ./_files/_staging-leak.nix ];
  };
in
{
  yen.page.one-page-fleet = {
    title = "A Real Multi-Host Fleet";
    section = yen.section.start;
    target = "docs/one-page-fleet.md";
    order = 30;
    summary = "Wire services automatically from host links, enforce a cross-host rule, and block a staging-to-prod mistake before build.";
    checks = {
      fleet-ok = res.ok;
      pg-got-postgres-backups-and-port =
        res.out.nixos.pg.services.postgresql.enable
        && res.out.nixos.pg.services.borgbackup.jobs.pg.enable
        && res.out.firewall.pg == [ 5432 ];
      web-got-db-host = res.out.nixos.web.environment.variables.DATABASE_HOST == "198.51.100.10";
      bad-change-refused = !staged.ok && b.any (v: v.invariant == "db-same-env") staged.newViolations;
    };
    body = ''
      A plain NixOS `assertions` check only sees one machine at a time.
      If a staging app points at a production database, `nixos-rebuild` on the staging host has no idea what environment the database belongs to.

      In Yen, one shared model lets services infer their own placement and lets rules check every host together.

      ## 1. Declare the relationship once

      Extend the standard `host` kind with two fields (`env` and `db`), then point `web.db` directly at `yen.host.pg`.
      There is no string hostname to mistype.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      ## 2. Derive services and enforce a fleet rule

      Nobody adds PostgreSQL, port `5432`, or Borg backups to `pg` by hand.
      `at.targetOf` watches the `db` field and activates `postgres` on any host that another machine points to.
      At the same time, `db-same-env` forbids any host from pointing to a database in a different environment.

      ${d.file ./_files/services.nix "modules/services.nix"}

      Verify the fleet and inspect what Yen generated for `pg` and `web`:

      ${d.sh ''
        nix eval .#yen.ok
        nix eval .#nixos
      ''}

      ${d.output "nix eval .#nixos + .#firewall" res.out}

      ## 3. Catch a cross-host mistake before deployment

      Now suppose someone (or an AI assistant) adds a staging host wired to the production database:

      ${d.file ./_files/_staging-leak.nix "changes/staging-leak.nix"}

      If that file lands in `modules/`, Yen refuses to export any `nixosConfigurations` and explains the violation at `nix eval --json .#invalid-flake-errors`.
      You can also test a proposed change without touching your repo using `agent.stage.stage`:

      ${d.output "agent.stage.stage verdict" {
        inherit (staged) ok reasons;
        violations = map (v: v.invariant) staged.newViolations;
      }}

      Next, see how to organize a repository for both flakes and flakeless Nix in [Repo Layout: Flakes & Flakeless](/start/project-layout/).
    '';
  };
}
