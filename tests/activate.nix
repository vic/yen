# Activation tests: Datalog-compiled `at` selectors (`where`, nested ref traversal, `nearest`,
# `via`, `targetOf`, `self`, `except`, conjunction records), `use` pull, `drop` self + subtree,
# `on` child scoping, diamond dedup, negation cycle `undefined`, ranked `settings`, and `explain`.
self:
let
  b = builtins;
  inherit (self.tests._shared)
    yen
    eq
    yes
    no
    hasCode
    ;

  fleet = yen.eval (
    {
      yen,
      at,
      types,
      reduce,
      ...
    }:
    {
      yen.kinds.system.fields.darwin = types.opt types.bool false;
      yen.system.linux = {
        darwin = false;
      };
      yen.system.darwin = {
        darwin = true;
      };

      yen.kinds.place.fields = {
        system = types.opt yen.kinds.system yen.system.linux;
        graphical = types.opt types.bool false;
      };
      yen.kinds.host = {
        extends = yen.kinds.place;
        fields = {
          owner = types.maybe yen.kinds.user;
          db = types.maybe yen.kinds.host;
        };
        spawns = {
          guest = yen.lib.pointing yen.kinds.guest.fields.on yen.guest;
          user =
            host:
            b.listToAttrs (
              map
                (u: {
                  inherit (u) name;
                  value = u;
                })
                [
                  yen.user.vic
                  yen.user.guestUser
                ]
            );
        };
        sinks = {
          tags = {
            reduce = reduce.list;
            into.out = { host, tags, ... }: { hostTags.${host.name} = tags; };
          };
          cfg = {
            reduce = reduce.merge;
            into.out = { host, cfg, ... }: { hostCfg.${host.name} = cfg; };
          };
        };
      };
      yen.kinds.guest = {
        extends = yen.kinds.place;
        fields.on = yen.kinds.host;
        spawns.user = _: { vic = yen.user.vic; };
        sinks.tags = {
          reduce = reduce.list;
          into.out = { guest, tags, ... }: { guestTags.${guest.name} = tags; };
        };
      };
      yen.kinds.user.sinks.utags = {
        reduce = reduce.set;
        into.out = { scope, utags, ... }: { userTags.${scope.id} = utags; };
      };
      yen.kinds.root.spawns.host = _: yen.host;

      yen.user.vic = { };
      yen.user.guestUser = { };

      yen.host.laptop = {
        system = yen.system.linux;
        graphical = true;
        owner = yen.user.vic;
        db = yen.host.dbbox;
        use = [
          yen.aspects.workstation
          yen.aspects.dev
          (yen.aspects.acme { email = "laptop@example.com"; })
        ];
      };
      yen.host.mac = {
        system = yen.system.darwin;
        owner = yen.user.vic;
        drop = [ yen.aspects.linuxOnly ];
      };
      yen.host.dbbox = {
        system = yen.system.linux;
      };
      yen.guest.headless = {
        on = yen.host.laptop;
        graphical = false;
      };

      # Diamond pull: workstation + dev BOTH pull `cli` -> must deliver ONCE!
      yen.aspects.cli = {
        tags = "cli";
      };
      yen.aspects.workstation = {
        use = [ yen.aspects.cli ];
        on.user.utags = "from-workstation";
      };
      yen.aspects.dev = {
        use = [ yen.aspects.cli ];
      };

      # `nearest kinds.place`: laptop->vic gets it, laptop->headless->vic does NOT!
      yen.aspects.graphical-place = {
        at = yen.kinds.place.where { graphical = true; };
      };
      yen.aspects.on-graphical = {
        at = yen.kinds.user.nearest yen.kinds.place yen.aspects.graphical-place;
        utags = "gui";
      };

      # Conjunction record + `at.self` in parent `where`!
      yen.aspects.is-owner = {
        at = {
          kind = yen.kinds.user;
          parent = yen.kinds.host.where { owner = at.self; };
        };
        utags = "owner";
      };

      # Nested ref traversal `where { system.darwin = true; }`
      yen.aspects.darwin-tag = {
        at = yen.kinds.place.where { system.darwin = true; };
        tags = "darwin";
      };

      # `targetOf` reverse-ref join via Datalog!
      yen.aspects.is-db-target = {
        at = yen.kinds.host.targetOf yen.kinds.host.fields.db (yen.kinds.host.where { graphical = true; });
        tags = "db-server";
      };

      # `drop` exclusion
      yen.aspects.linuxOnly = {
        at = yen.kinds.host;
        tags = "linux-only";
      };

      # Self-relative ranked `settings`
      yen.aspects.acme = {
        settings = {
          email = types.str;
          staging = types.opt types.bool false;
        };
        cfg = { settings, ... }: {
          acme = {
            inherit (settings) email staging;
          };
        };
      };
    }
  );

  # Negation cycle (`a` uses `b`, `b` drops `a`) -> `undefined`, fails closed!
  negCycle = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host = { };
      yen.host.h1 = { };
      yen.aspects.a = {
        at = yen.kinds.host;
        use = [ yen.aspects.b ];
      };
      yen.aspects.b = {
        drop = [ yen.aspects.a ];
      };
    }
  );

  # Typo in `where` caught statically with `unknown-field` + `near`!
  typoWhere = yen.eval (
    { yen, types, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host.fields.gpu = types.opt types.str "none";
      yen.host.h1 = { };
      yen.aspects.bad.at = yen.kinds.host.where { gpui = "nv"; };
    }
  );

  # Missing required setting caught!
  missingSetting = yen.eval (
    { yen, types, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host = { };
      yen.host.h1.use = [ yen.aspects.needEmail ];
      yen.aspects.needEmail.settings.email = types.str;
    }
  );

  # `at = yen.root` must match ONLY the root scope, never child scopes!
  rootOnly = yen.eval (
    { yen, reduce, ... }:
    {
      yen.kinds.root = {
        spawns.host = _: yen.host;
        sinks.marks = {
          reduce = reduce.list;
          into.out = { marks, ... }: { inherit marks; };
        };
      };
      yen.kinds.host = { };
      yen.host.h1 = { };
      yen.aspects.root-only = {
        at = yen.root;
        marks = { scope, ... }: scope.id;
      };
    }
  );

  # Regression: per-target predicate specialization must stratify `at.not yen.aspects.a`
  # cleanly without false predicate-level negation cycles!
  stratifiedNot = yen.eval (
    {
      yen,
      at,
      reduce,
      ...
    }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host.sinks.tags = {
        reduce = reduce.list;
        into.out = { host, tags, ... }: { tags.${host.name} = tags; };
      };
      yen.host.a = { };
      yen.host.b = { };
      yen.aspects = {
        base = {
          at = yen.host.a;
          tags = "base";
        };
        not-base = {
          at = at.all [
            yen.kinds.host
            (at.not yen.aspects.base)
          ];
          tags = "fallback";
        };
        with-base = {
          at = at.all [
            yen.kinds.host
            yen.aspects.base
          ];
          tags = "extra";
        };
      };
    }
  );
in
{
  fleet-ok = yes fleet.ok;
  diamond-single-delivery = eq (b.length (b.filter (x: x == "cli") fleet.out.hostTags.laptop)) 1;
  darwin-nested-ref-where = yes (b.elem "darwin" fleet.out.hostTags.mac);
  drop-excludes-linux-only-on-mac = no (b.elem "linux-only" fleet.out.hostTags.mac);
  target-of-reverse-ref = yes (b.elem "db-server" fleet.out.hostTags.dbbox);
  nearest-place-on-laptop-vic = yes (b.elem "gui" fleet.out.userTags."host:laptop/user:vic");
  nearest-place-excludes-headless-guest-vic = no (
    b.elem "gui" (fleet.out.userTags."host:laptop/guest:headless/user:vic" or [ ])
  );
  self-owner-matches-vic = yes (b.elem "owner" fleet.out.userTags."host:laptop/user:vic");
  self-owner-excludes-guest-user = no (
    b.elem "owner" fleet.out.userTags."host:laptop/user:guestUser"
  );
  on-child-aspect-active = yes (b.elem "from-workstation" fleet.out.userTags."host:laptop/user:vic");
  ranked-settings-resolved = eq fleet.out.hostCfg.laptop.acme {
    email = "laptop@example.com";
    staging = false;
  };
  explain-active-has-proof =
    yes
      (fleet.explain {
        __aspect = {
          path = [ "is-db-target" ];
        };
      } "host:dbbox").active;
  explain-by-aspect-name-string = yes (fleet.explain "is-db-target" "host:dbbox").active;
  graph-and-scopes-json-safe = yes (
    b.isString (b.toJSON fleet.graph) && b.isString (b.toJSON fleet.scopes)
  );
  neg-cycle-undefined = yes (negCycle.undefined != [ ]);
  neg-cycle-fails-closed = no negCycle.ok;
  where-typo-caught = yes (hasCode typoWhere "unknown-field");
  missing-setting-caught = yes (hasCode missingSetting "missing-setting");
  root-only-selector = eq rootOnly.out.marks [ "root" ];
  not-other-aspect-stratified = yes (
    stratifiedNot.ok
    && stratifiedNot.undefined == [ ]
    &&
      stratifiedNot.out.tags.a == [
        "base"
        "extra"
      ]
    && stratifiedNot.out.tags.b == [ "fallback" ]
  );
}
