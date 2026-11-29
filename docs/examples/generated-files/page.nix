# Recipes: Self-generating flake inputs, CI matrices, and fleet docs from live host data.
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
    modules = ./_files;
  };
in
{
  yen.page.generated-files = {
    title = "Self-Generating `flake.nix`, CI & Fleet Docs";
    section = yen.section.recipes;
    target = "docs/generated-files.md";
    order = 40;
    summary = "Keep `flake.nix` inputs, GitHub Actions host matrices, and fleet tables permanently in sync with your live hosts.";
    checks = {
      eval-ok = res.ok;
      flake-input-collected = res.out.flakeInputs.sops-nix.inputs.nixpkgs.follows == "nixpkgs";
      readme-lists-both-hosts =
        b.match ".*`api`.*`198\\.51\\.100\\.10`.*" res.out.repoFiles."HOSTS.md" != null
        && b.match ".*`db`.*`198\\.51\\.100\\.11`.*" res.out.repoFiles."HOSTS.md" != null;
      ci-matrix-has-both-hosts =
        b.fromJSON res.out.repoFiles.".github/workflows/hosts.json" == {
          matrix.host = [
            "api"
            "db"
          ];
        };
    };
    body = ''
      Because Yen already holds your entire fleet as typed data, your `flake.nix` inputs, `.github/workflows/ci.yml` host matrices, and fleet tables can be generated straight from live sinks so they always stay in sync as hosts change.
      This documentation site, Yen's own `README.md`, and Yen's GitHub Actions workflows are generated using this exact pattern.

      ${d.file ./_files/repo.nix "modules/repo-files.nix"}

      Inspect the generated files and collected flake inputs:

      ${d.output "nix eval .#repoFiles + .#flakeInputs" res.out}

      ## Writing files and checking drift in CI

      Expose a small writer app in `flake.nix` (or wire ${d.std.lib.flakeFile} for `flake-file`) so one command updates every generated file and CI fails if anyone forgets to regenerate:

      ${d.sh ''
        # Regenerate flake.nix, CI workflows, and fleet docs
        nix run .#write-files

        # Verify committed files match generated output in CI
        nix eval --json .#repoFiles | diff -u - <(check-committed-files)
      ''}

      Next, see how to track `sops`/`agenix` secrets as typed data and share one `pkgs` across identical hosts in [Zero-Drift Secrets & Shared `pkgs`](/recipes/secrets-and-shared-pkgs/).
    '';
  };
}
