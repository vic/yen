# Behavior: Sinks, built-in reducers, diamond deduplication, and forwarding (`into` / `intoParent`).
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
  clash = yenPkg.eval {
    args = {
      inherit std;
    };
    modules = [
      ./_files
      (
        { yen, ... }:
        {
          yen.aspects.dup-api = {
            at = yen.host.web;
            endpoints.api.port = 9999;
          };
        }
      )
    ];
  };
in
{
  yen.page.sinks-and-reducers = {
    title = "Custom Buckets & Merge Rules (Sinks)";
    section = yen.section.behavior;
    target = "docs/sinks-and-reducers.md";
    order = 20;
    summary = "Prevent silent list duplicates and key clashes by choosing an explicit combine rule (`reduce.*`) for every sink.";
    checks = {
      eval-ok = res.ok;
      both-endpoints-collected =
        res.out.endpoints.web.api.port == 8080 && res.out.endpoints.web.metrics.port == 9100;
      diamond-module-deduplicated = res.out.nixos.web.networking.search == [ "corp.internal" ];
      raw-overlay-preserved = res.out.overlayCount.web == 1;
      key-conflict-caught = !clash.ok && b.any (e: e.code == "key-conflict") clash.errors;
    };
    body = ''
      In plain NixOS modules, importing the same helper module through two paths can duplicate list entries silently, and two features claiming the same key can overwrite each other without warning.

      In Yen, every output bucket — called a **sink** — declares an explicit combine rule (`reduce`).
      `std.modules.all` already gives you `nixos`, `darwin`, `hm`, `firewall`, `unfree`, `persist`, `secrets`, and `services`, and you can add your own custom sinks to any kind.

      ${d.file ./_files/fleet.nix "modules/sinks.nix"}

      Here `api` and `metrics` both register distinct `endpoints` and both pull in `shared-search` (a diamond dependency).
      `reduce.modules` tags each module with its provenance `key` so `evalModules` only includes `corp.internal` once, and `raw = true` keeps the overlay function untouched.

      ${d.file ./_files/aspects.nix "modules/features.nix"}

      Inspect the collected sinks:

      ${d.output "nix eval .#endpoints + .#nixos + .#overlayCount" res.out}

      If a second aspect also tries to register `endpoints.api`, `reduce.keyed` refuses the fleet immediately with `key-conflict`:

      ${d.output "nix eval --json .#yen.errors (on duplicate endpoint)" (
        map (e: {
          inherit (e) code error;
        }) clash.errors
      )}

      ## Choosing the right reducer

      ${d.table
        [ "Reducer" "Behavior" "Great for" ]
        [
          [
            "`reduce.modules`"
            "Wraps each module with a provenance `key` so diamond imports deduplicate cleanly"
            "`nixos`, `darwin`, `hm`"
          ]
          [
            "`reduce.keyed keyFn`"
            "Merges entries by key; errors (`key-conflict`) on collisions"
            "Services, secrets, ports, CI runners"
          ]
          [
            "`reduce.layers`"
            "Merges `{ rank; set; }` records; higher rank wins, equal rank errors"
            "Explicit layered defaults and overrides"
          ]
          [
            "`reduce.merge`"
            "Deep-merges attrsets; errors (`merge-conflict`) on leaf clashes"
            "Structured JSON/YAML outputs"
          ]
          [
            "`reduce.set` / `reduce.list` / `reduce.flat`"
            "Deduplicated list, ordered list, or concatenated lists"
            "Firewall ports, `unfree` names, paths"
          ]
          [
            "`reduce.one` / `reduce.maybe` / `reduce.last`"
            "Exactly 1 item, 0..1 items, or last item in deterministic order"
            "Single owner, `osConfig`, primary value"
          ]
          [
            "`reduce.elements`"
            "Preserves full `{ from; aspect; origin; value; }` provenance records"
            "Audit tables and generated docs"
          ]
        ]
      }

      ## Forwarding sinks (`into` and `intoParent`)

      - **`into.<target>`**: turns a reduced sink into another sink on the same machine or on `root` (`out`). For example, `std.modules.machines` forwards `os` into both `nixos` and `darwin`.
      - **`intoParent.<target>`**: forwards a child's sink up to its parent host (for example, embedding a user's `hm` sink into the host's `home-manager.users.<name>`).
      - **`yen.lib.many [ a b ]`**: emit multiple items from one aspect; **`yen.lib.lit fn`**: emit a raw function without Yen pre-filling its arguments.

      Next, see how users request host services upward while standalone homes stay isolated in [Host ↔ User Wiring & Walled Homes](/behavior/bidirectional-composition/).
    '';
  };
}
