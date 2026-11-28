# Recipes: Generating committed repo files (`README.md`, CI workflows) straight from fleet sinks.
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
  yen.page.generated-files = {
    title = "Generated Files & CI Workflows";
    section = yen.section.recipes;
    target = "docs/generated-files.md";
    order = 50;
    summary = "Generate `README.md`, `CONTRIBUTING.md`, and GitHub Actions workflows straight from your fleet sinks so docs never drift.";
    checks = {
      eval-ok = res.ok;
      readme-generated =
        res.out.files."README.md" == "# Fleet\n\n- **api** (`192.0.2.10`)\n- **db** (`192.0.2.11`)\n";
    };
    body = ''
      Hand-written host tables and CI files drift the day someone adds a machine.
      In Yen, you collect file texts into a `repoFiles` sink.
      A flake app writes them, and CI diffs them against committed files.

      ${d.file ./_files/repo.nix "modules/repo.nix"}

      Inspect the generated file contents directly with `nix eval --json .#files`:

      ${d.output "nix eval .#files" res.out.files}

      Yen uses this pattern in its own `docs/` fleet.
      Every workflow, issue form, `README.md`, `CONTRIBUTING.md`, and site page is written by `nix run ./docs#write-files` and checked by `nix flake check ./docs`.

      Next, see how to migrate an existing NixOS repo or Den config in [From NixOS & Flakes](/migrate/from-nixos-and-flakes/).
    '';
  };
}
