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
    summary = "Adopt Yen gradually: run check-only invariants, add `.#yen.targets` to an existing flake, or split `configuration.nix`.";
    checks = {
      check-only-ok = checkRes.ok;
      clash-caught = !clashRes.ok && b.any (v: v.invariant == "unique-addr") clashRes.check.violations;
      incremental-module-ready = b.length incRes.targets.host.laptop.module.imports == 1;
    };
    body = ''
      You do not need a flag-day rewrite to start using Yen.
      Pick the step that fits your repository today.

      ## 1. Check a fleet you already have (zero host migration)

      Model your existing hosts, IPs, and relationships in one small file and verify invariants with `nix eval .#yen.ok` while your hosts stay untouched:

      ${d.file ./_files/check-only.nix "modules/check-only.nix"}

      Run the check locally or in CI:

      ${d.sh ''
        nix eval .#yen.ok
        nix eval --json .#yen.check.violations
      ''}

      If a second host reuses `192.0.2.10`, Yen flags the duplicate right away:

      ${d.output "nix eval --json .#yen.check.violations" {
        cleanOk = checkRes.ok;
        clashViolations = map (v: v.invariant) clashRes.check.violations;
      }}

      ## 2. Import one host incrementally via `.#yen.targets`

      Keep your existing `nixpkgs.lib.nixosSystem` call and add `(yen.eval ./modules).targets.host.laptop.module` (or `inputs.fleet.yen.targets.host.laptop.module`) to its `modules` list:

      ${d.file ./_files/_incremental.nix "modules/laptop.nix"}

      ${d.fileLang "nix" ./_files/_legacy-flake.txt "flake.nix"}

      Then build and activate `laptop` with your usual `sudo nixos-rebuild switch --flake .#laptop`.

      ## 3. Move features out of `configuration.nix` one aspect at a time

      Move `ssh`, `users`, `desktop`, and per-host hardware into small aspect files under `modules/`.
      Verify identical outputs before deleting the old glue by comparing `nixosConfigurations.<host>.config.system.build.toplevel.drvPath`.

      Coming from Den? Read [From Den](/migrate/from-den/).
    '';
  };
}
