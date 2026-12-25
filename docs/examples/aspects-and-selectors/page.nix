# Behavior: Self-contained aspects, `at` selectors, `use` composition, and `drop` opt-outs.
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
  typo = yenPkg.eval {
    args = {
      inherit std;
    };
    modules = [
      ./_files
      (
        { yen, ... }:
        {
          yen.aspects.typo-ssh = {
            at = yen.kinds.host;
            nixoss.services.openssh.enable = true;
          };
        }
      )
    ];
  };
in
{
  yen.page.aspects-and-selectors = {
    title = "Targeting Features Without `mkIf`";
    section = yen.section.behavior;
    target = "docs/aspects-and-selectors.md";
    order = 10;
    summary = "Attach features automatically using `at` selectors, pull in dependencies with `use`, and opt individual hosts out with `drop`.";
    checks = {
      eval-ok = res.ok;
      db1-got-postgres-backup-and-telemetry =
        res.out.nixos.db1.services.postgresql.enable
        && res.out.nixos.db1.services.borgbackup.jobs.db1.enable
        && res.out.nixos.db1.services.prometheus.exporters.node.enable;
      app1-got-client-and-dropped-telemetry =
        res.out.nixos.app1.environment.variables.DATABASE_HOST == "198.51.100.10"
        && !(res.out.nixos.app1 ? services);
      nested-firewall-aspect-active =
        res.active."net.firewall"."host:db1"
        && res.targets.host.db1.sinks.firewall == [ { tcp = [ 5432 ]; } ];
      aspect-typo-failed-closed =
        !typo.ok
        && b.elem "nixos" (
          b.concatMap (e: if e.code == "unknown-sink" then e.near or [ ] else [ ]) typo.errors
        );
    };
    body = ''
      In Yen, each feature is an **aspect** that declares *where* it applies using `at`.
      Adding a database link (`app1.db = yen.host.db1`) lets both the server feature and client feature activate automatically from one shared fact.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      Notice three things in `aspects.nix`:
      - `postgres-server` uses `yen.at.targetOf` so pointing `app1.db = yen.host.db1` turns on PostgreSQL and pulls in `borg-backup` via `use` automatically.
      - `eu-db-client` uses `yen.at.via` to match any host whose `db` belongs to `yen.cluster.eu`.
      - `app1` opts out of `telemetry` cleanly with `drop = [ yen.aspects.telemetry ]` — no boolean flag needed.

      ${d.file ./_files/aspects.nix "modules/aspects.nix"}

      Check what each host received:

      ${d.output "nix eval .#nixos" res.out.nixos}

      ## Everyday `at` selectors

      Every `at` selector runs inside Yen's ${d.tupu}-inspired Datalog solver, so relationships work in both directions and compose cleanly.

      ${d.table
        [ "Selector" "When it matches" ]
        [
          [
            "`yen.kinds.host` / `yen.host.app1`"
            "Every host (including sub-kinds), or one specific host"
          ]
          [
            "`yen.kinds.host.where { workstation = true; }`"
            "Schema-checked field match (`yen.at.neq`, `yen.at.gt`, `yen.at.oneOf`, `yen.at.contains`, `yen.at.exists`, `yen.at.nonEmpty`, `yen.at.matches`)"
          ]
          [
            "`yen.at.all [ ... ]` / `yen.at.anyOf [ ... ]` / `yen.at.not S`"
            "Logical AND, OR, and NOT"
          ]
          [
            "`yen.at.parent S` / `yen.at.under S` / `yen.at.nearest K S`"
            "Match based on the enclosing host or ancestor"
          ]
          [
            "`yen.at.has S` / `yen.at.child S` / `yen.at.sibling S`"
            "Match based on users, guests, or sibling placements"
          ]
          [
            "`yen.at.via fieldRef S`"
            "Follow a reference field (`host.db`) and match the target"
          ]
          [
            "`yen.at.targetOf fieldRef S`"
            "Reverse link: match any host pointed to by `fieldRef`"
          ]
          [
            "`yen.at.rule ({ S, ... }: ...)`"
            "Multi-hop Datalog rules (see [Derived Topology & Multi-Hop Rules](/datalog/relations-and-rules/))"
          ]
        ]
      }

      ## Composing and overriding features

      - **`use = [ yen.aspects.foo ]`**: pull in another feature automatically (deduplicated even when two branches pull in the same feature).
      - **Nested aspects (`yen.aspects.net.firewall` & `aspects.<child>`)**: group aspects by namespace (`yen.aspects.net.firewall = { at = ...; firewall.tcp = [ 5432 ]; }`) — even when a sub-aspect shares a sink name like `firewall` — or attach child aspects directly via `aspects.<name> = { ... }` (both parent `yen.aspects.user` and child `yen.aspects.user.gui` become first-class `AspectRef`s and merge across files).
      - **`on.user = { ... }`**: emit config onto child users from a host-level feature.
      - **`drop = [ yen.aspects.foo ]`** / **`drop.subtree = [ ... ]`**: opt a host (or an entire host + its users) out of a feature without editing upstream code.
      - **`invariant = { H }: ...`**: attach an inline Datalog invariant right on the aspect (with an optional custom `message`) so policy travels with the feature.
      - **Fail-closed typo detection**: mistyping a sink or aspect key (such as `nixoss` instead of `nixos`) fails at `nix eval` with `near` spelling suggestions rather than silently dropping config.

      Next, see how Yen collects and merges outputs without silent collisions in [Custom Buckets & Merge Rules (Sinks)](/behavior/sinks-and-reducers/).
    '';
  };
}
