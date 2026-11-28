# Reference: Errors as data (`errors`, `warnings`, `invalid-flake-errors`) and Yen vs NixOS modules.
{
  yen,
  yenPkg,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  res = yenPkg.eval ./_files;
  blocked = yenPkg.eval [
    ./_files/fleet.nix
    ./_files/_require-backup.nix
  ];
  badModule = yenPkg.eval {
    options.foo = 1;
    config.bar = 2;
  };
in
{
  yen.page.errors-and-principles = {
    title = "Errors as Data & Yen vs NixOS Modules";
    section = yen.section.reference;
    target = "docs/errors-and-principles.md";
    order = 10;
    summary = "Understand Yen's structured error records, non-blocking warnings, and how Yen modules differ from NixOS `evalModules`.";
    checks = {
      eval-ok = res.ok;
      warning-collected = b.any (w: w.code == "dead-sink") res.warnings;
      custom-error-fails-closed =
        !blocked.ok
        && blocked.out ? invalid-flake-errors
        && b.any (e: e.error == "host `web` has no backup target") blocked.errors;
      nixos-keys-caught = !badModule.ok && b.any (e: e.code == "unknown-module-key") badModule.errors;
    };
    body = ''
      ## Errors as data

      Yen never uses `throw` or `abort` for user mistakes.
      Every error is a plain JSON-safe record with `code`, `from`, `error`, and `fix` (plus `near` suggestions on typos).

      - Emit into the built-in **`errors`** sink to fail closed (`.#yen.ok` becomes `false`, and deploy outputs are replaced by `.#invalid-flake-errors`).
      - Non-blocking engine advisories (such as `dead-sink` when a sink receives values with no consumer) appear in **`nix eval --json .#yen.warnings`**.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      ${d.file ./_files/_require-backup.nix "modules/require-backup.nix"}

      Inspect warnings and structured errors directly from your shell:

      ${d.sh ''
        nix eval --json .#yen.warnings
        nix eval --json .#invalid-flake-errors
      ''}

      ${d.output "nix eval --json .#yen.warnings + .#yen.errors" {
        baseWarnings = map (w: w.code) res.warnings;
        blockedOk = blocked.ok;
        blockedErrors = map (e: e.error) blocked.errors;
      }}

      ## Yen modules are not NixOS modules

      A Yen module only accepts `imports`, `yen`, and `_file` at the top level.
      Passing NixOS `options` or `config` keys directly gives `unknown-module-key` right away.
      Instead, NixOS modules live **inside** a sink (such as `nixos = { ... }: ...;`) where Yen hands them to `nixpkgs.lib.nixosSystem`.

      ${d.table
        [ "NixOS module pattern" "Yen equivalent" ]
        [
          [
            "`options.foo = mkOption ...`"
            "`yen.kinds.<k>.fields.foo = types.<t>;`"
          ]
          [
            "`default = f config`"
            "`types.derive T (self: ...)`"
          ]
          [
            "`mkIf cond { ... }`"
            "An aspect with `at = yen.kinds.<k>.where { ... };`"
          ]
          [
            "`mkDefault` / `mkForce`"
            "Ranked `settings` (or `reduce.layers`)"
          ]
          [
            "`assertions = [ ... ]`"
            "`yen.invariants.<name>` (whole-fleet Datalog rules)"
          ]
          [
            "`attrsOf (submodule ...)`"
            "Nested kinds (`yen.kinds.host.kinds.disk`) or child kinds via `spawns`"
          ]
        ]
      }

      See every error code listed mechanically in [Error Codes Reference](/reference/errors-reference/).
    '';
  };
}
