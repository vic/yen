# Reference: Structured errors as data, dead-sink detection, and a NixOS-to-Yen cheat sheet.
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
    modules = [ ./_files/fleet.nix ];
  };
  blocked = yenPkg.eval {
    args = {
      inherit std;
    };
    modules = [
      ./_files/fleet.nix
      ./_files/_require-backup.nix
    ];
  };
in
{
  yen.page.errors-and-principles = {
    title = "Errors as Data & Yen vs NixOS Modules";
    section = yen.section.reference;
    target = "docs/errors-and-principles.md";
    order = 10;
    summary = "Understand why Yen collects every error as structured JSON instead of aborting on `throw`, plus a NixOS-to-Yen pattern table.";
    checks = {
      base-ok-with-dead-sink-warning = res.ok && b.any (w: w.code == "dead-sink") res.warnings;
      custom-error-blocked-build =
        !blocked.ok
        && blocked.out ? invalid-flake-errors
        && b.any (e: b.match ".*no backup target.*" e.error != null) blocked.errors;
    };
    body = ''
      NixOS `evalModules` stops at the first `throw` or `abort` and prints a long stack trace.
      Yen never calls `throw` or `abort` inside the engine — it collects every type error, conflict, and policy violation into structured records (`{ code; from; error; fix; near?; }`) and refuses to export deployable outputs until `.#yen.ok` is `true`.

      ## 1. Dead-sink warnings and custom errors

      If a feature emits into a sink that nothing reads or forwards (like `droppedFirewall` below), Yen flags a `dead-sink` warning so silent typos never vanish.
      And any aspect can emit into the built-in `errors` sink to fail a build closed with a clear message:

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      ${d.file ./_files/_require-backup.nix "modules/require-backup.nix"}

      Inspect both warnings and blocking errors right from your shell:

      ${d.sh ''
        nix eval --json .#yen.warnings
        nix eval --json .#yen.errors
      ''}

      ${d.output "nix eval --json .#yen.warnings + .#yen.errors" {
        warnings = map (w: {
          inherit (w) code sink warning;
        }) res.warnings;
        blockedOk = blocked.ok;
        errors = map (e: {
          inherit (e) code from error;
        }) blocked.errors;
      }}

      ## 2. NixOS modules vs Yen at a glance

      ${d.table
        [ "Familiar NixOS / Home Manager pattern" "How you do it in Yen" ]
        [
          [
            "Manual `imports = [ ... ]` + `import-tree`"
            "Pass `./modules` to `yen.mkFlake` or `yen.eval` (`_`-prefixed paths skipped)"
          ]
          [
            "`mkHost` helpers + `specialArgs` plumbing"
            "Typed `yen.host.<name>` records + `{ host, pkgs, config, ... }:` directly in aspects"
          ]
          [
            "String tags + `lib.mkIf (host.role == \"db\")`"
            "Checked ref enums (`yen.gpu.nvidia`) + `at = yen.kinds.host.where { ... }`"
          ]
          [
            "`lib.mkDefault` / `lib.mkForce` priority battles"
            "Loud `two-answers` on data conflicts + explicit `cascade`, aspect `settings`, and `reduce.layers`"
          ]
          [
            "Duplicate list items on diamond imports"
            "`reduce.modules` tags every module with its provenance `key`"
          ]
          [
            "Per-host `assertions` that miss other hosts"
            "Whole-fleet `yen.invariants` + optional Lean 4 proof certificates"
          ]
          [
            "Duplicating `allowUnfreePredicate` in OS + HM"
            "`std.modules.resources` bubbles `unfree`, `firewall`, `persist`, and `secrets` automatically"
          ]
          [
            "Copy-pasting MCP/skill configs across tools"
            "Tool-agnostic shared sinks consumed independently by each tool"
          ]
        ]
      }

      Next, browse plain-English definitions of every Yen term in the [Glossary](/reference/glossary/).
    '';
  };
}
