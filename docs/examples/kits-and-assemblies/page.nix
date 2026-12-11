# Std: Building multi-role kits, composing stacks with `parts`, and instantiating isolated assemblies.
{
  yen,
  yenPkg,
  std,
  ...
}:
let
  b = builtins;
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
  providerCycle = yenPkg.eval (
    { yen, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host.fields = {
        a = yen.types.str;
        b = yen.types.str;
      };
      yen.host.h1 = { };
      yen.kits.cyc.roles.r.provides.fields = {
        a = { b, ... }: b;
        b = { a, ... }: a;
      };
      yen.assemblies.c = yen.kits.cyc { r.at = yen.kinds.host; };
    }
  );
  webJobs = res.out.nixos.web.services.borgbackup.jobs;
in
{
  yen.page.kits-and-assemblies = {
    title = "Building Composable Kits & Assemblies";
    section = yen.section.std;
    target = "docs/kits-and-assemblies.md";
    order = 40;
    summary = "Package multi-host services as self-contained kits with typed slots, inline role invariants, pure Stage 2 field providers, and isolated assemblies.";
    checks = {
      eval-ok = res.ok;
      web-got-both-isolated-jobs =
        webJobs."daily/borg".repo == "borg@198.51.100.10:/srv/backups"
        && webJobs."daily/borg".startAt == "daily"
        && webJobs.offsite.repo == "borg@198.51.100.20:/srv/backups"
        && webJobs.offsite.startAt == "weekly";
      parts-wired-sshd-too =
        res.out.nixos.web.services.openssh.enable && res.out.nixos.nas1.services.openssh.enable;
      role-use-and-single-role-bind-worked =
        res.out.nixos.nas1.services.prometheus.exporters.node.enable
        && res.out.nixos.web.users.motd == "Managed by Yen";
      provides-fields-populated-inventory =
        res.inventory.host.web.backupRepos == [
          "borg@web@198.51.100.30"
          "borg@web@198.51.100.30"
        ];
      provides-cycle-rejected =
        !providerCycle.ok && b.any (e: e.code == "data-provider-cycle") providerCycle.errors;
    };
    body = ''
      A **kit** (`yen.kits.<name>`) is a generic, parameterized multi-role blueprint with zero hardcoded hostnames or personal settings.
      An **assembly** (`yen.assemblies.<name>`) wires that kit onto concrete machines — and separate assemblies of the same kit stay completely isolated so `peers.server.one` in `daily` never mixes with `offsite`.

      ## 1. Define a kit and bundle it with `parts`

      Here `backup` defines a `server` role (exporting its IP via `exports.repoHost`) and a `client` role (configuring a BorgBackup job from `peers.server.one`).
      Then `managed-backup` composes `backup` and ${d.std.kits.sshd} together using `parts` with zero glue code:

      ${d.file ./_files/kit.nix "modules/kits/backup.nix"}

      ## 2. Stamp out two isolated assemblies

      Notice `web` participates in **both** `daily` (backing up to `nas1` with SSH included) and `offsite` (backing up weekly to `nas2`).
      Each assembly resolves its own `peers.server.one` cleanly:

      ${d.file ./_files/assemblies.nix "modules/assemblies.nix"}

      Inspect what `web` received in NixOS:

      ${d.output "nix eval .#nixos.web" res.out.nixos.web}

      ## Kit superpowers at a glance

      - **Typed `slots` and `.bind { ... }`**: kits declare sink/type slots (`slots.nixos = ...`) and call `yen.emit slots.nixos ...` instead of hardcoding global sink names; callers can override them with `kit.bind { ... }` or `{ bind = { ... }; ... }`.
      - **Direct role membership (`yen.facts.has`)**: kit and role `invariants` match `yen.facts.has kit.roles.server H` directly on the bound host `H` (zero `_member` synthetic scopes!).
      - **Role composition (`use`, `drop`, `set`, `invariant`)**: each role can pull in aspects (`use`), opt out (`drop`), pass settings (`set`), and carry an inline `invariant`.
      - **Self-contained `aspects`, `invariants`, and `private`**: bundle helper aspects, Datalog invariants, and kit-private kinds/sinks/relations with zero namespace collisions across kits.
      - **Single-role shorthand**: kits with a single role can put `settings`, `use`, and `emit` directly at top level without `roles = { default = ...; }`.
      - **Stage 2 pure `provides.fields`**: roles can compute typed host/instance fields in deterministic `yen.graphs.topo` DAG order (circular dependencies fail closed with `data-provider-cycle`).
      - **Cardinality bounds (`min` / `max`), `exports`/`peers`, and `parts`**: enforce server counts, keep assemblies isolated, and bundle sub-kits declaratively.

      Next, explore all 17 ready-to-use kits shipped in `std` in [Built-In Kits Catalog](/std/standard-kits/).
    '';
  };
}
