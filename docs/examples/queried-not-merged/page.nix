# Model: Data is queried, not merged — `two-answers`, `declaredIn`, `helpers`, `cascade`, and ranked `settings`.
{
  yen,
  yenPkg,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  res = yenPkg.eval ./_files;
  conflict = yenPkg.eval [
    ./_files/fleet.nix
    ./_files/aspects.nix
    ./_files/_conflict.nix
  ];
in
{
  yen.page.queried-not-merged = {
    title = "Data Is Queried, Not Merged";
    section = yen.section.model;
    target = "docs/queried-not-merged.md";
    order = 40;
    summary = "Split data across files with zero silent overrides (`two-answers`), fall back via `cascade`, and rank aspect `settings`.";
    checks = {
      eval-ok = res.ok;
      api-cascaded-utc = res.out.cfg.api.tz == "UTC" && res.out.cfg.api.email == "ops@example.com";
      eu-overrode-both =
        res.out.cfg.eu.tz == "Europe/Berlin"
        && res.out.cfg.eu.email == "eu@example.com"
        && res.out.cfg.eu.staging;
      conflict-caught = !conflict.ok && b.any (e: e.code == "two-answers") conflict.errors;
    };
    body = ''
      You can spread one host's fields across many files.
      If two files set different fields on the same host, Yen collects both.
      If two files give different values for the **same** field, Yen never picks a silent winner.
      It returns a `two-answers` error naming both files.

      When you actually want fallback or ranked overrides, write that intent explicitly using `yen.lib.cascade` or ranked aspect `settings`:

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      ${d.file ./_files/aspects.nix "modules/aspects.nix"}

      Inspect the resolved configuration with `nix eval .#cfg`.
      `api` inherits `"UTC"` from `prod` and the aspect default, while `eu` overrides both its timezone and ACME settings via instance `use`.
      Specificity rises in this order: schema default, ancestor `set`, scope `set`, aspect `use`, and instance `use`.

      ${d.output "nix eval .#cfg" res.out.cfg}

      ## What happens on an accidental conflict

      If a third file sets `yen.host.eu.tz = "America/Chicago";`, Yen refuses to guess.
      Running `nix eval --json .#yen.errors` names both conflicting files:

      ${d.output "nix eval --json .#yen.errors" (
        map (e: {
          inherit (e) code error;
        }) conflict.errors
      )}

      Run `nix eval --json .#yen.declaredIn` to see which file declared any path, and share functions across modules via `yen.helpers`.
      Next, learn how aspects target scopes in [Aspects & Selectors (`at`)](/behavior/aspects-and-selectors/).
    '';
  };
}
