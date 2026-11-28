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
      same-output = byEval.out == byFlake;
    };
    body = ''
      Yen does not force you into flakes, and it does not require an importer library.
      Put your fleet modules in one `modules/` folder and load that same folder from `flake.nix`, `default.nix`, or `query.nix`.

      When you pass a directory path to `yen.eval` or `yen.mkFlake`, Yen walks every `*.nix` file recursively in sorted order.
      Any file or folder starting with `_` (such as `_notes.nix` or `_hardware/`) is skipped automatically.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      ${d.file ./_files/hosts.nix "modules/hosts.nix"}

      ## Using it with a flake (`mkFlake`)

      `yen.mkFlake` evaluates your modules and returns `result.flake`, failing closed if there are errors or invariant violations:

      ${d.fileLang "nix" ./_files/_flake.txt "flake.nix"}

      ## Using it without flakes (`eval`)

      `yen.eval` returns the full result record (`ok`, `out`, `flake`, `errors`, `check`, `scopes`, `graph`, `ask`):

      ${d.fileLang "nix" ./_files/_default.txt "default.nix"}

      Both entrypoints produce the exact same output, and `_notes.nix` was skipped (`moduleCount = 2`):

      ${d.value {
        moduleCount = byEval.meta.moduleCount;
        out = byFlake;
      }}

      Next, pick a starter project from [Templates](/start/templates/) or dive into [Kinds, Inheritance & Ref Enums](/model/kinds-and-extends/).
    '';
  };
}
