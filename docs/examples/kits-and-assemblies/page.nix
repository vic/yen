# Std: Building multi-role kits, composing stacks with `parts`, and instantiating isolated assemblies.
{
  yen,
  yenPkg,
  std,
  ...
}:
let
  d = yen.helpers.docs;
  res = yenPkg.eval {
    args = {
      inherit std;
    };
    modules = [
      ./_files
      d.stdOut
    ];
  };
  webJobs = res.out.nixos.web.services.borgbackup.jobs;
in
{
  yen.page.kits-and-assemblies = {
    title = "Building Composable Kits & Assemblies";
    section = yen.section.std;
    target = "docs/kits-and-assemblies.md";
    order = 40;
    summary = "Package multi-host services as typed kits, bundle smaller kits together via `parts`, and stamp out isolated assemblies.";
    checks = {
      eval-ok = res.ok;
      web-got-both-isolated-jobs =
        webJobs."daily/borg".repo == "borg@198.51.100.10:/srv/backups"
        && webJobs."daily/borg".startAt == "daily"
        && webJobs.offsite.repo == "borg@198.51.100.20:/srv/backups"
        && webJobs.offsite.startAt == "weekly";
      parts-wired-sshd-too =
        res.out.nixos.web.services.openssh.enable && res.out.nixos.nas1.services.openssh.enable;
    };
    body = ''
      Writing a reusable multi-host service in plain NixOS modules is painful.
      You either hardcode hostnames (so you can never run two clusters side by side) or build fragile helper functions that pass IPs back and forth by hand.

      A **kit** (`yen.kits.<name>`) is a parameterized multi-role blueprint.
      An **assembly** (`yen.assemblies.<name>`) stamps that kit onto concrete hosts — and two assemblies of the same kit stay completely isolated so `peers.server.one` in one assembly never mixes with another.

      ## 1. Define a kit and bundle it with `parts`

      Here `backup` defines a `server` role (exporting its IP via `exports.repoHost`) and a `client` role (configuring a BorgBackup job from `peers.server.one`).
      Then `managed-backup` composes `backup` and `std.kits.sshd` together using `parts` with zero glue code:

      ${d.file ./_files/kit.nix "modules/kits/backup.nix"}

      ## 2. Stamp out two isolated assemblies

      Notice `web` participates in **both** `daily` (backing up to `nas1` with SSH included) and `offsite` (backing up weekly to `nas2`).
      Each assembly resolves its own `peers.server.one` cleanly:

      ${d.file ./_files/assemblies.nix "modules/assemblies.nix"}

      Inspect what `web` received in NixOS:

      ${d.output "nix eval .#nixos.web" res.out.nixos.web}

      ## Kit superpowers at a glance

      - **Cardinality bounds (`min` / `max`)**: setting `min = 1; max = 1;` on `server` guarantees every assembly has exactly one server (missing or duplicate servers fail closed).
      - **Typed `exports` and `peers`**: roles publish facts (`exports`), and peer roles read `peers.<role>.one`, `peers.<role>.maybe`, or `peers.<role>.all`.
      - **Composable `parts`**: higher-level stack kits (`homelab`, `managed-backup`) wire smaller kits together declaratively.

      Next, explore all 9 ready-to-use kits shipped in `std` in [Built-In Kits Catalog](/std/standard-kits/).
    '';
  };
}
