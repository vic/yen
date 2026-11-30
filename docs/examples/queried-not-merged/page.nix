# Model: Explicit conflict reporting (`two-answers`), `cascade`, ranked `settings`, and `yen.reduce.layers`.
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
    title = "Explicit Defaults & Layered Overrides";
    section = yen.section.model;
    target = "docs/queried-not-merged.md";
    order = 40;
    summary = "Surface accidental field conflicts immediately (two-answers) and express intentional defaults with cascade, aspect settings, and yen.reduce.layers.";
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
      As a multi-host configuration grows, it helps to distinguish between **fixed fleet facts** and **layered defaults**.
      Yen handles both explicitly:
      - You can spread one host's fields across several files freely, as long as each file sets distinct fields.
      - If two files give different values for the **same** field, Yen reports a `two-answers` error naming both files instead of guessing.
      - When you want fallback defaults or layered overrides, you state that intent with `yen.cascade`, typed aspect `settings`, or `yen.reduce.layers`.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      ${d.file ./_files/aspects.nix "modules/aspects.nix"}

      Here `api` inherits `"UTC"` from `yen.env.prod`, `"ops@example.com"` from `set`, and `vm.swappiness = 60` from rank `10`.
      `eu` overrides all three cleanly — its own `tz`, host-level `use` settings, and a rank `50` sysctl layer:

      ${d.output "nix eval .#nixos" res.out.nixos}

      ## Surfacing accidental conflicts immediately

      If another file also sets `yen.host.eu.tz = "America/Chicago";`, `nix eval --json .#yen.errors` names both conflicting files:

      ${d.output "nix eval --json .#yen.errors" (
        map (e: {
          inherit (e) code error;
        }) conflict.errors
      )}

      ## How override priority works

      - **Aspect `settings`**: narrower bindings win cleanly (`schema default` < `set` < `aspect use` < `host/user use`), and equal-rank conflicts report `settings-conflict`.
      - **Layered sinks (`yen.reduce.layers`)**: higher numeric `rank` wins (`50` beats `10`), while two differing values at the same rank report `layer-conflict`.
      - **Provenance**: run `nix eval --json .#yen.declaredIn` at any time to see which file declared any field or aspect.

      Next, target features declaratively across hosts in [Targeting Features Without `mkIf`](/behavior/aspects-and-selectors/).
    '';
  };
}
