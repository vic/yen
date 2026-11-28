# Start: A complete mini-fleet on one page — data, reverse-ref placement, Datalog invariant, and staged refusal.
{
  yen,
  yenPkg,
  agent,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  res = yenPkg.eval ./_files;
  staged = agent.stage.stage {
    base = [ ./_files ];
    change = [ ./_files/_api-in-lab.nix ];
  };
in
{
  yen.page.one-page-fleet = {
    title = "A Fleet on One Page";
    section = yen.section.start;
    target = "docs/one-page-fleet.md";
    order = 30;
    summary = "See a full mini-fleet in three files: typed data, fact-driven services, a cross-host rule, and a blocked change.";
    checks = {
      fleet-ok = res.ok;
      db-inferred-postgres = b.elem "postgresql" res.out.hosts.db.services;
      web-has-no-postgres = !(b.elem "postgresql" res.out.hosts.web.services);
      bad-change-refused = !staged.ok && b.any (v: v.invariant == "db-same-env") staged.newViolations;
    };
    body = ''
      Here is what a real fleet looks like before you add platform wiring.
      Three small files define two environments, three hosts, automatic service placement, and one cross-host rule.

      First, describe the schema for environments and hosts.

      ${d.file ./_files/kinds.nix "modules/kinds.nix"}

      Next, list your environments and hosts.
      Notice `web` points directly at `yen.host.db`, never at a string hostname.

      ${d.file ./_files/data.nix "modules/data.nix"}

      Now add behavior and one cross-host rule.
      Nobody assigns `postgres` to `db` by hand.
      `at.targetOf` places `postgres` on any host that another host points to with `db`.

      ${d.file ./_files/behavior.nix "modules/behavior.nix"}

      Verify the fleet and inspect every host's FQDN and inferred services:

      ${d.sh ''
        nix eval .#yen.ok
        nix eval .#hosts
      ''}

      ${d.output "nix eval .#hosts" res.out.hosts}

      ## Catching a broken change before deployment

      Suppose someone (or an agent) proposes adding `api` in `lab` wired to the `prod` database:

      ${d.file ./_files/_api-in-lab.nix "changes/api-in-lab.nix"}

      If you add that file and run `nixos-rebuild switch --flake .#api`, Yen refuses to build and exposes the violation via `nix eval --json .#invalid-flake-errors`.
      Staging the change first with `agent.stage.stage` rejects it before touching the repo:

      ${d.output "agent.stage.stage verdict" {
        inherit (staged) ok reasons;
        violations = map (v: v.invariant) staged.newViolations;
      }}

      Next, see how to organize a repository for both flakes and flakeless Nix in [Flakes & Flakeless Nix](/start/project-layout/).
    '';
  };
}
