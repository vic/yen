# Start: Growing from two hosts to a multi-host fleet with reverse-ref placement and separated fleet rules.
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
    title = "Growing to a Multi-Host Fleet";
    section = yen.section.start;
    target = "docs/one-page-fleet.md";
    order = 30;
    summary = "Derive services from host relationships and keep whole-fleet policy in its own dedicated rules file.";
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
      Once your setup spans multiple servers that depend on each other, Yen lets services derive their own placement from host links and lets whole-fleet rules check every host together before building.

      ## 1. Declare the relationship (`modules/hosts.nix`)

      Extend `host` with two typed fields (`env` and `db`), then point `web.db` directly at `yen.host.pg`:

      ${d.file ./_files/fleet.nix "modules/hosts.nix"}

      ## 2. Derive services (`modules/services.nix`)

      `yen.at.targetOf` activates `postgres` (along with port `5432` and `borg-backup`) on any host referenced by another machine's `db` field:

      ${d.file ./_files/services.nix "modules/services.nix"}

      ## 3. Keep fleet policy in its own file (`modules/rules.nix`)

      Putting whole-fleet invariants in `rules.nix` keeps policy cleanly separated from service modules:

      ${d.file ./_files/rules.nix "modules/rules.nix"}

      Verify the fleet and inspect what Yen generated for `pg` and `web`:

      ${d.sh ''
        nix eval .#yen.ok
        nix eval .#nixos
      ''}

      ${d.output "nix eval .#nixos + .#firewall" res.out}

      ## 4. Catch a cross-environment link before deployment

      Suppose a change adds a staging host pointing at the production database:

      ${d.file ./_files/_staging-leak.nix "changes/staging-leak.nix"}

      Yen refuses to export deployable outputs and reports the violation at `nix eval --json .#invalid-flake-errors`.
      Staging the edit first with `agent.stage.stage` gives the same verdict without touching your repo:

      ${d.output "agent.stage.stage verdict" {
        inherit (staged) ok reasons;
        violations = map (v: v.invariant) staged.newViolations;
      }}

      Next, see how to organize a repository for both flakes and flakeless Nix in [Repo Layout: Flakes & Flakeless](/start/project-layout/).
    '';
  };
}
