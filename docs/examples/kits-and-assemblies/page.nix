# Std: First-class `yen.kits`, `parts` composition, `yen.assemblies`, and isolated `peers.<role>`.
{
  yen,
  yenPkg,
  ...
}:
let
  d = yen.helpers.docs;
  res = yenPkg.eval ./_files;
in
{
  yen.page.kits-and-assemblies = {
    title = "Kits, Parts & Assemblies";
    section = yen.section.std;
    target = "docs/kits-and-assemblies.md";
    order = 10;
    summary = "Package multi-host protocols as `yen.kits`, compose kits via `parts`, and wire fleets with isolated `yen.assemblies`.";
    checks = {
      eval-ok = res.ok;
      daily-points-to-nas1 = res.out.jobs.web.daily.server == "192.0.2.10";
      offsite-points-to-nas2 = res.out.jobs.web.offsite.server == "192.0.2.20";
    };
    body = ''
      A **kit** (`yen.kits.<name>`) packages a reusable multi-role protocol without hardcoding any host names from your fleet.
      Every kit can declare:

      - Typed **`settings`** validated per assembly.
      - Named **`roles`** with optional `min` and `max` cardinality bounds.
      - **`exports`** produced by one role and read by sibling roles via `peers.<role>.{all,one,maybe}`.
      - **`parts`** that instantiate sub-kits inside a bundle kit.

      ${d.file ./_files/kit.nix "modules/kit.nix"}

      Now instantiate that kit twice as separate **assemblies** (`daily` and `offsite`).
      Each assembly spawns isolated member scopes (`host:web/_member:daily.client`, `host:web/_member:offsite.client`), so `peers.server.one` never leaks across assemblies:

      ${d.file ./_files/assemblies.nix "modules/assemblies.nix"}

      Verify both assemblies and inspect the generated backup jobs with `nix eval`:

      ${d.sh ''
        nix eval .#yen.ok
        nix eval .#jobs
      ''}

      ${d.output "nix eval .#jobs" res.out.jobs}

      Next, see the standard multi-platform topology in [Multi-Platform Machines & Targets](/std/machines-and-targets/).
    '';
  };
}
