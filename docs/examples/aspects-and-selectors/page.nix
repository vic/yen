# Behavior: Aspects, `at` relational selectors, `use`/`drop`/`on`, and `result.explain` on real Postgres/app wiring.
{
  yen,
  yenPkg,
  ...
}:
let
  d = yen.helpers.docs;
  res = yenPkg.eval ./_files;
  whyPrimary = res.explain { __aspect.path = [ "postgres-primary" ]; } "cluster:eu/host:db1";
in
{
  yen.page.aspects-and-selectors = {
    title = "Aspects & Selectors (`at`)";
    section = yen.section.behavior;
    target = "docs/aspects-and-selectors.md";
    order = 10;
    summary = "Derive services from fleet relationships using `at.targetOf`, `at.via`, `use`/`drop`/`on`, and `.#yen.explain`.";
    checks = {
      eval-ok = res.ok;
      db1-got-postgres-and-borg =
        res.out.nixos.db1.services.postgresql.enable
        && res.out.nixos.db1.services.borgbackup.jobs.pg.enable;
      app1-got-database-host = res.out.nixos.app1.environment.variables.DATABASE_HOST == "192.0.2.10";
      explain-active = whyPrimary.active && (res.explain "postgres-primary" "cluster:eu/host:db1").active;
    };
    body = ''
      In a typical NixOS repo, adding a database means editing both the database host and every app host that talks to it.
      With Yen's `at` selectors (powered by ${d.tupu}-inspired Datalog), pointing `app1.primary = yen.host.db1` installs PostgreSQL and backups on `db1` and sets `DATABASE_HOST` on `app1` automatically.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      ${d.file ./_files/aspects.nix "modules/aspects.nix"}

      Inspect the generated NixOS config or ask Yen why `postgres-primary` activated on `db1`:

      ${d.sh ''
        nix eval .#nixos
        nix eval --json .#yen.explain --apply 'f: f "postgres-primary" "cluster:eu/host:db1"'
      ''}

      ${d.output "nix eval .#nixos" res.out.nixos}

      ## Composition keys on aspects and instances

      - **`use = [ yen.aspects.a ];`** pulls in another aspect at the same scope (deduplicated even in diamonds).
      - **`drop = [ yen.aspects.a ];`** (or `drop.subtree = [ ... ];`) opts one scope or an entire subtree out of an aspect.
      - **`on.user = { use = [ yen.aspects.shell ]; ... };`** emits or activates aspects on matching child scopes of that kind.
      - **`nix eval --json .#yen.explain`** shows the proof tree for why an aspect activated or stayed off on any scope.

      ## Selector combinators (`at`)

      ${d.table
        [ "Combinator" "What it matches" ]
        [
          [
            "`yen.kinds.host`, `yen.host.web`, `yen.aspects.x`"
            "Scope has that kind (or sub-kind), instance, or active aspect"
          ]
          [
            "`at.all [ ... ]`, `at.anyOf [ ... ]`, `at.not s`"
            "Combine or negate selectors cleanly"
          ]
          [
            "`yen.kinds.host.where { ... }`"
            "Schema-checked field filters (`neq`, `gt`, `gte`, `lt`, `lte`, `oneOf`, `contains`, `nonEmpty`, `exists`, `isNull`, `matches`)"
          ]
          [
            "`at.parent s`, `at.under s`, `at.nearest K s`"
            "Parent, any ancestor, or nearest ancestor-or-self of kind `K` matches `s`"
          ]
          [
            "`at.child s`, `at.has s`, `at.sibling s`"
            "Children, some descendant, or some sibling matches `s`"
          ]
          [
            "`at.via FieldRef s`, `at.targetOf FieldRef s`, `at.self`"
            "Follow a ref field forward, match reverse links, or bind the current scope"
          ]
          [
            "`at.rule fn`, `at.pred desc fn`"
            "Custom pure-Nix Datalog rule or labeled predicate escape hatch"
          ]
        ]
      }

      Next, see how sinks combine and deduplicate modules in [Sinks, Reducers & Forwarding](/behavior/sinks-and-reducers/).
    '';
  };
}
