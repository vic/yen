# Start: Project layout — one `modules/` tree for both flakes and flakeless Nix.
{
  yen,
  yenPkg,
  ...
}:
let
  d = yen.helpers.docs;
  byEval = yenPkg.eval ./_files;
  byFlake = yenPkg.mkFlake { } ./_files;
in
{
  yen.page.project-layout = {
    title = "Flakes & Flakeless Nix";
    section = yen.section.start;
    target = "docs/project-layout.md";
    order = 40;
    summary = "Share one `modules/` folder between `flake.nix` (`mkFlake`) and plain Nix (`eval`), with zero importer boilerplate.";
    checks = {
      eval-ok = byEval.ok;
      skipped-underscore-file = byEval.meta.moduleCount == 2;
      same-output = byEval.out == builtins.removeAttrs byFlake [ "yen" ] && byFlake.yen.ok;
    };
    body = ''
      Yen does not force you into flakes, and it does not require an importer library.
      Put your fleet modules in one `modules/` folder and load that same folder from `flake.nix` or `default.nix`.

      When you pass a directory path to `yen.eval` or `yen.mkFlake`, Yen walks every `*.nix` file recursively in sorted order.
      Any file or folder starting with `_` (such as `_notes.nix` or `_hardware/`) is skipped automatically.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      ${d.file ./_files/hosts.nix "modules/hosts.nix"}

      ## Using it with a flake (`mkFlake`)

      `yen.mkFlake` evaluates `./modules` and exports both your deployable outputs at the root and the inspection handle at `.#yen`.
      If any error or invariant fails, all deployable outputs disappear and `.#invalid-flake-errors` explains why.

      ${d.fileLang "nix" ./_files/_flake.txt "flake.nix"}

      Run verification, query, and build commands directly against the flake:

      ${d.sh ''
        nix eval .#yen.ok
        nix eval .#yen.meta.moduleCount
        nix eval .#nixos
        # With std.lib.nixos wired, activate a host with:
        sudo nixos-rebuild switch --flake .#web
      ''}

      ## Using it without flakes (`eval`)

      Without flakes, `default.nix` calls `yen.eval` directly and exposes every inspection attribute (`ok`, `errors`, `check`, `out`, `scopes`, `ask`) at the top level:

      ${d.fileLang "nix" ./_files/_default.txt "default.nix"}

      Inspect and build a flakeless fleet with `nix eval` or `nix-instantiate`:

      ${d.sh ''
        nix eval --json -f default.nix ok
        nix eval -f default.nix out.nixos
        # Or with classic Nix:
        nix-instantiate --eval --strict --json -A ok
      ''}

      Both entrypoints produce the exact same output, and `_notes.nix` was skipped (`moduleCount = 2`):

      ${d.output "nix eval .#nixos" byFlake.nixos}

      Next, pick a starter project from [Templates](/start/templates/) or dive into [Kinds, Inheritance & Ref Enums](/model/kinds-and-extends/).
    '';
  };
}
