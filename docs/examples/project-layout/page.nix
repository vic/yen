# Start: Repo layout for flakes (`mkFlake`) and flakeless Nix (`eval`) with automatic directory loading.
{
  yen,
  yenPkg,
  std,
  ...
}:
let
  d = yen.helpers.docs;
  byEval = yenPkg.eval {
    args = {
      inherit std;
    };
    modules = [
      ./_files
      d.stdOut
    ];
  };
  byFlake =
    yenPkg.mkFlake
      {
        inherit std;
      }
      [
        ./_files
        d.stdOut
      ];
in
{
  yen.page.project-layout = {
    title = "Repo Layout: Flakes & Flakeless";
    section = yen.section.start;
    target = "docs/project-layout.md";
    order = 40;
    summary = "Organize one `modules/` tree that works with both `flake.nix` (`mkFlake`) and `default.nix` (`eval`), with no importer boilerplate.";
    checks = {
      eval-ok = byEval.ok;
      skipped-underscore-file = byEval.meta.moduleCount == 5;
      same-output = byEval.out == builtins.removeAttrs byFlake [ "yen" ] && byFlake.yen.ok;
    };
    body = ''
      Most custom NixOS repos accumulate fragile `imports = [ ... ]` lists or pull in a third-party directory loader like `import-tree`.
      Yen walks any directory you pass to `yen.mkFlake` or `yen.eval` automatically in sorted order.
      Any file or folder starting with `_` is ignored, making `_hardware/` or `_notes.nix` easy to keep beside your modules.

      <FileTree>
      - flake.nix
      - default.nix *(optional, for flakeless Nix)*
      - modules/
        - hosts.nix
        - features/
          - desktop.nix
          - postgres.nix
        - _hardware/
          - web-hardware.nix *(skipped by auto-loader, imported explicitly)*
        - _notes.nix *(skipped)*
      </FileTree>

      Here is a minimal module inside `./modules`:

      ${d.file ./_files/hosts.nix "modules/hosts.nix"}

      ## Using a flake (`mkFlake`)

      `yen.mkFlake` evaluates `./modules` and puts your build outputs (`nixosConfigurations`, `homeConfigurations`, `packages`) at the flake root.
      It also attaches `.#yen` for verification and queries.
      If any rule or type check fails, deployable outputs disappear and `.#invalid-flake-errors` explains why.

      ${d.fileLang "nix" ./_files/_flake.txt "flake.nix"}

      Verify and activate from your shell:

      ${d.sh ''
        nix eval .#yen.ok
        nix eval .#nixos
        # With std.lib.nixos wired, activate a machine with:
        sudo nixos-rebuild switch --flake .#web
      ''}

      ## Using plain Nix without flakes (`eval`)

      Yen works without flakes too.
      Call `yen.eval` from `default.nix` on the exact same `./modules` folder:

      ${d.fileLang "nix" ./_files/_default.txt "default.nix"}

      Run checks or build outputs with `nix eval` or classic `nix-instantiate`:

      ${d.sh ''
        nix eval --json -f default.nix ok
        nix eval -f default.nix out.nixos
        nix-instantiate --eval --strict --json -A ok
      ''}

      Both entrypoints produce the exact same output, and `_notes.nix` was skipped automatically:

      ${d.output "nix eval .#nixos" byFlake.nixos}

      Next, explore all five starter repos in [Starter Templates](/start/templates/).
    '';
  };
}
