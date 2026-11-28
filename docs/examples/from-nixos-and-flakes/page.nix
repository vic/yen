# Migration: Adopting Yen from `configuration.nix` or an existing NixOS flake step by step.
{
  yen,
  yenPkg,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  checkRes = yenPkg.eval ./_files/check-only.nix;
  incRes = yenPkg.eval ./_files/_incremental.nix;
  clashRes = yenPkg.eval [
    ./_files/check-only.nix
    (
      { yen, ... }:
      {
        yen.host.clone = {
          addr = "192.0.2.10";
          region = yen.region.eu;
        };
      }
    )
  ];
in
{
  yen.page.from-nixos-and-flakes = {
    title = "From NixOS & Flakes";
    section = yen.section.migrate;
    target = "docs/from-nixos-and-flakes.md";
    order = 10;
    summary = "Adopt Yen gradually: start with check-only invariants, import `result.targets` into an existing flake, or split `configuration.nix`.";
    checks = {
      check-only-ok = checkRes.ok;
      clash-caught = !clashRes.ok && b.any (v: v.invariant == "unique-addr") clashRes.check.violations;
      incremental-module-ready = b.length incRes.targets.host.laptop.module.imports == 1;
    };
    body = ''
      You do not need a flag-day rewrite to start using Yen.
      Pick the step that fits your repository today.

      ## 1. Check a fleet you already have (zero host migration)

      Model your existing hosts, IPs, and relationships in one small file and run cross-host Datalog invariants in CI while your hosts stay untouched:

      ${d.file ./_files/check-only.nix "modules/check-only.nix"}

      If a second host reuses `192.0.2.10`, Yen flags the duplicate right away:

      ${d.value {
        cleanOk = checkRes.ok;
        clashViolations = map (v: v.invariant) clashRes.check.violations;
      }}

      ## 2. Import one host incrementally via `result.targets`

      Keep your existing `nixpkgs.lib.nixosSystem` call and add `result.targets.host.laptop.module` to its `modules` list:

      ${d.file ./_files/_incremental.nix "modules/laptop.nix"}

      ${d.fileLang "nix" ./_files/_legacy-flake.txt "flake.nix"}

      ## 3. Move features out of `configuration.nix` one aspect at a time

      Move `ssh`, `users`, `desktop`, and per-host hardware into small aspect files under `modules/`.
      Verify identical outputs before deleting the old glue by comparing `nixosConfigurations.<host>.config.system.build.toplevel.drvPath`.

      Coming from Den? Read [From Den](/migrate/from-den/).
    '';
  };
}
