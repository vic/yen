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
      deep-merge-merged-attrs-and-lists =
        res.out.deepConfig.web.tls == {
          minVersion = "1.3";
          alpn = [ "h2" ];
        }
        &&
          res.out.deepConfig.web.corsOrigins == [
            "https://app.example.org"
            "https://metrics.example.org"
          ];
      contextual-into-filtered-workstations = !(res.out.deepConfig ? laptop);
      eval-with-applied-callable = res.out.banner.web == "Welcome to web";
      parent-read-and-forwarded-upward = res.out.endpoints.web."alice-on-web".port == 7070;
    };
    body = ''
      Every output bucket in Yen — called a **sink** — declares an explicit combine rule (`reduce`).
      `yen.reduce.modules` deduplicates diamond imports cleanly via provenance keys, `yen.reduce.keyed` catches duplicate names immediately, and ${d.std.modules.all} ships ${d.std.sinks.machine.nixos}, ${d.std.sinks.machine.darwin}, ${d.std.sinks.user.hm}, ${d.std.sinks.machine.firewall}, ${d.std.sinks.place.unfree}, ${d.std.sinks.machine.persist}, ${d.std.sinks.machine.secrets}, and ${d.std.sinks.machine.services} ready to use.

      ${d.file ./_files/fleet.nix "modules/sinks.nix"}

      Here `api` and `metrics` both register distinct `endpoints` and both pull in `shared-search` (a diamond dependency).
      `yen.reduce.modules` tags each module with its provenance `key` so `evalModules` only includes `corp.internal` once, and `raw = true` keeps the overlay function untouched.

      ${d.file ./_files/aspects.nix "modules/features.nix"}

      Inspect the collected sinks:

      ${d.output "nix eval .#endpoints + .#nixos + .#overlayCount" res.out}

      If a second aspect also tries to register `endpoints.api`, `yen.reduce.keyed` refuses the fleet immediately with `key-conflict`:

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
            "`yen.reduce.modules`"
            "Wraps each module with a provenance `key` so diamond imports deduplicate cleanly"
            "`nixos`, `darwin`, `hm`"
          ]
          [
            "`yen.reduce.keyed keyFn`"
            "Merges entries by key; errors (`key-conflict`) on collisions"
            "Services, secrets, ports, CI runners"
          ]
          [
            "`yen.reduce.layers`"
            "Merges `{ rank; set; }` records; higher rank wins, equal rank errors"
            "Explicit layered defaults and overrides"
          ]
          [
            "`yen.reduce.merge`"
            "Deep-merges attrsets; errors (`merge-conflict`) on leaf clashes"
            "Structured JSON/YAML outputs"
          ]
          [
            "`yen.reduce.deepMerge`"
            "Recursively merges attrsets and concatenates lists (rightmost scalar wins)"
            "Layered structured configs with list appending"
          ]
          [
            "`yen.reduce.evalWith args val`"
            "Applies or partially applies callable values with `args`; returns non-callables verbatim"
            "Evaluating `raw = true` callbacks inside `into`"
          ]
          [
            "`yen.reduce.set` / `yen.reduce.list` / `yen.reduce.flat`"
            "Deduplicated list, ordered list, or concatenated lists"
            "Firewall ports, `unfree` names, paths"
          ]
          [
            "`yen.reduce.one` / `yen.reduce.maybe` / `yen.reduce.last`"
            "Exactly 1 item, 0..1 items, or last item in deterministic order"
            "Single owner, `osConfig`, primary value"
          ]
          [
            "`yen.reduce.elements`"
            "Preserves full `{ from; aspect; origin; value; }` provenance records"
            "Audit tables and generated docs"
          ]
        ]
      }

      ## Forwarding sinks (`into`, `intoParent`, contextual `{ at; emit; wrap?; }`, and `parent`)

      - **`into.<target>`**: turns a reduced sink into another sink on the same machine or on `root` (`out`). For example, ${d.std.modules.machines} forwards ${d.std.sinks.machine.os} into both ${d.std.sinks.machine.nixos} and ${d.std.sinks.machine.darwin}.
      - **Contextual `{ at; emit; wrap?; }`**: guard an `into` or `intoParent` rule with an `at` selector (and optional `wrap` middleware) so forwarding only runs on matching scopes — above, `deepConfig.into.out` forwards only for `workstation = false` hosts.
      - **`intoParent.<target>` & `parent` in `sources`**: forwards a child's sink up to its parent scope (like embedding a user's ${d.std.sinks.user.hm} sink into `home-manager.users.<name>`), while child aspects and `intoParent` handlers can read `parent` directly from `sources`.
      - **`yen.many [ a b ]`**: emit multiple items from one aspect; **`yen.lit fn`**: emit a raw function without Yen pre-filling its arguments.

      Next, see how users request host services upward while standalone homes stay isolated in [Host ↔ User Wiring & Walled Homes](/behavior/bidirectional-composition/).
    '';
  };
}
