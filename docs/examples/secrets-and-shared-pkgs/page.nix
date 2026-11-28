# Recipes: Secrets as typed data (with orphan checks & redaction) and per-system shared `pkgs`.
{
  yen,
  yenPkg,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  res = yenPkg.eval ./_files;
in
{
  yen.page.secrets-and-shared-pkgs = {
    title = "Secrets as Data & Shared `pkgs`";
    section = yen.section.recipes;
    target = "docs/secrets-and-shared-pkgs.md";
    order = 40;
    summary = "Model secrets as typed refs with orphan checks and SHA-256 redaction, and share one evaluated `pkgs` across hosts.";
    checks = {
      eval-ok = res.ok;
      secrets-scoped-to-owners =
        res.out.secrets.app1 == [ "db-pass" ]
        && res.out.secrets.app2 == [ "db-pass" ]
        && res.out.secrets.special == [ ];
      key-redacted = b.substring 0 7 res.data.secret.db-pass.sopsKey == "sha256:";
      app2-follows-app1 =
        res.out.sharedPkgs.app2.follower
        && res.out.sharedPkgs.app2.leader == "app1"
        && !res.out.sharedPkgs.app1.follower;
    };
    body = ''
      Two practical fleet tricks work together cleanly in Yen:

      1. **Secrets as typed data:** declare `yen.kinds.secret` with `owners = types.listOf yen.kinds.host`.
         Each host receives only the secrets naming it, `types.secret` redacts sensitive values across queries, and a Datalog invariant catches orphan secrets automatically.
      2. **Shared `pkgs` across hosts:** mark identical NixOS hosts with `sharedPkgs = true`. Elect the first host as leader, and point followers at `out.nixosConfigurations.<leader>.pkgs` via `nixpkgs.pkgs` to save RAM and evaluation time.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      Evaluating this fleet routes `db-pass` only to `app1` and `app2`, redacts `sopsKey`, and makes `app2` follow `app1`'s `pkgs`:

      ${d.value {
        secrets = res.out.secrets;
        redactedKey = res.data.secret.db-pass.sopsKey;
        sharedPkgs = res.out.sharedPkgs;
      }}

      Next, see how a Yen fleet generates repo files and CI workflows in [Generated Files & CI Workflows](/recipes/generated-files/).
    '';
  };
}
