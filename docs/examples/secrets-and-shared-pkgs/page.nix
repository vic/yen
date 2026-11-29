# Recipes: Zero-drift sops/agenix secrets as typed data and sharing one `pkgs` across identical hosts.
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
    modules = [
      ./_files
      d.stdOut
    ];
  };
  orphanSecret = yenPkg.eval {
    args = {
      inherit std;
    };
    modules = [
      ./_files
      (
        { yen, ... }:
        {
          yen.secret.forgotten-key.sopsFile = "secrets/old.yaml";
        }
      )
    ];
  };
in
{
  yen.page.secrets-and-shared-pkgs = {
    title = "Zero-Drift Secrets & Shared `pkgs`";
    section = yen.section.recipes;
    target = "docs/secrets-and-shared-pkgs.md";
    order = 50;
    summary = "Verify every `sops` or `agenix` secret has an owner before build, and share one evaluated `pkgs` across matching hosts to cut RAM usage.";
    checks = {
      eval-ok = res.ok;
      sops-wired-from-typed-ref = res.out.nixos.app1.sops.secrets.db-pass.sopsFile == "secrets/prod.yaml";
      shared-pkgs-leader-and-follower =
        res.out.pkgsPlan.app1.role == "leader"
        && res.out.pkgsPlan.app2.role == "follower"
        && res.out.pkgsPlan.app2.inheritFrom == "app1";
      orphan-secret-caught =
        !orphanSecret.ok && b.any (v: v.invariant == "secret-has-owner") orphanSecret.check.violations;
    };
    body = ''
      Two practical optimizations pay off as soon as your fleet grows past a couple of NixOS machines:

      1. **Typed secrets**: instead of string secret names scattered across `sops.secrets` or `age.secrets`, declare each secret as typed data (`yen.secret.<name>`) and enforce an invariant that no secret is orphaned.
      2. **Shared `pkgs`**: evaluating `nixpkgs` separately for five identical `x86_64-linux` servers multiplies evaluation RAM and time. Elect one leader per architecture automatically and pass its `pkgs` to followers (`nixpkgs.pkgs = nixosConfigurations.''${leader}.pkgs`).

      ${d.file ./_files/fleet.nix "modules/secrets-and-pkgs.nix"}

      Inspect the generated `sops.secrets` wiring and the automatic `pkgs` leader/follower plan:

      ${d.output "nix eval .#nixos.app1.sops + .#pkgsPlan" {
        app1Sops = res.out.nixos.app1.sops;
        inherit (res.out) pkgsPlan;
      }}

      If someone leaves an unowned secret behind (`yen.secret.forgotten-key.sopsFile = "secrets/old.yaml";`), `secret-has-owner` catches it immediately:

      ${d.output "nix eval --json .#yen.check.violations (unowned secret)" (
        map (v: {
          inherit (v) invariant at;
        }) orphanSecret.check.violations
      )}

      Next, adopt Yen alongside your existing NixOS flake without a rewrite in [Adopting Yen Incrementally](/migrate/from-nixos-and-flakes/).
    '';
  };
}
