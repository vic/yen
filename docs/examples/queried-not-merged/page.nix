# Model: Replacing `mkForce` battles with loud conflicts, `cascade`, ranked `settings`, and `reduce.layers`.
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
      ./_files/fleet.nix
      ./_files/aspects.nix
      d.stdOut
    ];
  };
  conflict = yenPkg.eval {
    args = {
      inherit std;
    };
    modules = [
      ./_files/fleet.nix
      ./_files/aspects.nix
      ./_files/_conflict.nix
    ];
  };
in
{
  yen.page.queried-not-merged = {
    title = "No More `mkForce` Wars";
    section = yen.section.model;
    target = "docs/queried-not-merged.md";
    order = 40;
    summary = "Catch accidental field collisions loudly (`two-answers`) and express intentional overrides cleanly with `cascade`, aspect `settings`, and `reduce.layers`.";
    checks = {
      eval-ok = res.ok;
      api-inherited-defaults =
        res.out.nixos.api.time.timeZone == "UTC"
        && res.out.nixos.api.security.acme.defaults.email == "ops@example.com"
        && res.out.nixos.api.boot.kernel.sysctl."vm.swappiness" == 60;
      eu-overrode-cleanly =
        res.out.nixos.eu.time.timeZone == "Europe/Berlin"
        && res.out.nixos.eu.security.acme.defaults.email == "eu@example.com"
        && res.out.nixos.eu.security.acme.defaults.server == "staging"
        && res.out.nixos.eu.boot.kernel.sysctl."vm.swappiness" == 10;
      conflict-caught = !conflict.ok && b.any (e: e.code == "two-answers") conflict.errors;
    };
    body = ''
      In a large NixOS repo, silent merges cause the worst bugs.
      Two modules set the same option, someone adds `lib.mkForce`, and six months later nobody knows which file actually won.

      Yen separates **facts** from **layered overrides**:
      - You can spread one host's fields across several files freely, as long as each file sets different fields.
      - If two files give different values for the **same** field, Yen never guesses a winner. It fails with `two-answers` and names both files.
      - When you actually want defaults and overrides, you state the rule explicitly with `yen.lib.cascade`, typed aspect `settings`, or `reduce.layers`.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      ${d.file ./_files/aspects.nix "modules/aspects.nix"}

      Here `api` inherits `"UTC"` from `yen.env.prod`, `"ops@example.com"` from `set`, and `vm.swappiness = 60` from rank `10`.
      `eu` overrides all three cleanly — its own `tz`, host-level `use` settings, and a rank `50` sysctl layer:

      ${d.output "nix eval .#nixos" res.out.nixos}

      ## Why accidental conflicts fail loudly

      If another file also sets `yen.host.eu.tz = "America/Chicago";`, Yen refuses to pick a silent winner.
      `nix eval --json .#yen.errors` points straight at both conflicting files:

      ${d.output "nix eval --json .#yen.errors" (
        map (e: {
          inherit (e) code error;
        }) conflict.errors
      )}

      ## How override priority works

      - **Aspect `settings`**: a narrower binding always beats a broader one (`schema default` < `set` < `aspect use` < `host/user use`). Equal-rank conflicts still error.
      - **Layered sinks (`reduce.layers`)**: higher numeric `rank` wins (`50` beats `10`), while two conflicting values at the same rank fail closed.
      - **Provenance**: run `nix eval --json .#yen.declaredIn` at any time to see which file declared any field or aspect.

      Next, target features across hosts without `lib.mkIf` in [Targeting Features Without `mkIf`](/behavior/aspects-and-selectors/).
    '';
  };
}
