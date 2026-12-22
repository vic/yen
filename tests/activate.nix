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
      ...
    }:
    {
      yen.kinds.system.fields.darwin = yen.types.opt yen.types.bool false;
      yen.system.linux = {
        darwin = false;
      };
      yen.system.darwin = {
        darwin = true;
      };

      yen.kinds.place.fields = {
        system = yen.types.opt yen.kinds.system yen.system.linux;
        graphical = yen.types.opt yen.types.bool false;
      };
      yen.kinds.host = {
        extends = yen.kinds.place;
        fields = {
          owner = yen.types.maybe yen.kinds.user;
          db = yen.types.maybe yen.kinds.host;
        };
        spawns = {
          guest = yen.pointing yen.kinds.guest.fields.on yen.guest;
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
            reduce = yen.reduce.list;
            into.out = { host, tags, ... }: { hostTags.${host.name} = tags; };
          };
          cfg = {
            reduce = yen.reduce.merge;
            into.out = { host, cfg, ... }: { hostCfg.${host.name} = cfg; };
          };
        };
      };
      yen.kinds.guest = {
        extends = yen.kinds.place;
        fields.on = yen.kinds.host;
        spawns.user = _: { vic = yen.user.vic; };
        sinks.tags = {
          reduce = yen.reduce.list;
          into.out = { guest, tags, ... }: { guestTags.${guest.name} = tags; };
        };
      };
      yen.kinds.user.sinks.utags = {
        reduce = yen.reduce.set;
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

      # Conjunction record + `yen.at.self` in parent `where`!
      yen.aspects.is-owner = {
        at = {
          kind = yen.kinds.user;
          parent = yen.kinds.host.where { owner = yen.at.self; };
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
          email = yen.types.str;
          staging = yen.types.opt yen.types.bool false;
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
    { yen, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host.fields.gpu = yen.types.opt yen.types.str "none";
      yen.host.h1 = { };
      yen.aspects.bad.at = yen.kinds.host.where { gpui = "nv"; };
    }
  );

  # Missing required setting caught!
  missingSetting = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host = { };
      yen.host.h1.use = [ yen.aspects.needEmail ];
      yen.aspects.needEmail.settings.email = yen.types.str;
    }
  );

  # `at = yen.root` must match ONLY the root scope, never child scopes!
  rootOnly = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root = {
        spawns.host = _: yen.host;
        sinks.marks = {
          reduce = yen.reduce.list;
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

  # Regression: per-target predicate specialization must stratify `yen.at.not yen.aspects.a`
  # cleanly without false predicate-level negation cycles!
  stratifiedNot = yen.eval (
    {
      yen,
      ...
    }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host.sinks.tags = {
        reduce = yen.reduce.list;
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
          at = yen.at.all [
            yen.kinds.host
            (yen.at.not yen.aspects.base)
          ];
          tags = "fallback";
        };
        with-base = {
          at = yen.at.all [
            yen.kinds.host
            yen.aspects.base
          ];
          tags = "extra";
        };
      };
    }
  );

  # Multi-file nested settings merge + self.set (rank 150) vs aspect.set (rank 100)
  # + `ty.combine` on settings + `isAspectLeaf` typo catch!
  settingsEnhancements = yen.eval [
    ({ yen, ... }: {
      yen.kinds.root = {
        spawns.host = _: yen.host;
        set = [ (yen.aspects.svc { tags = [ "root" ]; }) ];
      };
      yen.kinds.host.sinks.outCfg = {
        reduce = yen.reduce.merge;
        into.out = { host, outCfg, ... }: { ${host.name} = outCfg; };
      };
      yen.host.h1 = {
        set = [
          (yen.aspects.svc {
            net.port = 8443;
            tags = [ "host-set" ];
          })
        ];
        use = [ (yen.aspects.svc { tags = [ "host-use" ]; }) ];
      };
      yen.aspects.svc = {
        at = yen.kinds.host;
        settings = {
          net.port = yen.types.opt yen.types.port 80;
          tags = yen.types.combine yen.reduce.flat (yen.types.opt (yen.types.listOf yen.types.str) [ ]);
        };
        outCfg = { settings, ... }: settings;
      };
      yen.aspects.aspSet = {
        at = yen.kinds.host;
        set = [ (yen.aspects.svc { net.port = 9000; }) ];
      };
    })
    ({ yen, ... }: {
      yen.aspects.svc.settings.net.host = yen.types.opt yen.types.str "0.0.0.0";
    })
  ];

  settingsCombineClash = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root = {
        spawns.host = _: yen.host;
        set = [ (yen.aspects.svc { meta.k = 1; }) ];
      };
      yen.kinds.host = { };
      yen.host.h1 = {
        use = [ (yen.aspects.svc { meta.k = 2; }) ];
      };
      yen.aspects.svc = {
        at = yen.kinds.host;
        settings.meta = yen.types.combine yen.reduce.merge (
          yen.types.opt (yen.types.attrsOf yen.types.int) { }
        );
      };
    }
  );

  aspectTypoNested = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host.sinks.ports.reduce = yen.reduce.list;
      yen.host.h1 = { };
      yen.aspects.tag = { };
      yen.aspects.bad.portss.enable = true;
    }
  );

  aspectTypoScalar = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host.sinks.ports.reduce = yen.reduce.list;
      yen.host.h1 = { };
      yen.aspects.foo.portss = 80;
    }
  );

  # Full First-Class Nested Aspects (Style A + Style B + sink/meta collision immunity + cross-file merge)
  nestedAspectsFleet = yen.eval [
    (
      { yen, ... }:
      {
        yen.kinds.root.spawns.host = _: yen.host;
        yen.kinds.host = {
          fields.tier = yen.types.opt yen.types.str "prod";
          sinks = {
            tags = {
              reduce = yen.reduce.list;
              into.out = { host, tags, ... }: { tags.${host.name} = tags; };
            };
            firewall = {
              reduce = yen.reduce.list;
              into.out = { host, firewall, ... }: { firewall.${host.name} = firewall; };
            };
          };
        };
        yen.host.web = {
          tier = "prod";
          use = [
            yen.aspects.opt-in-fw
            (yen.aspects.ai.claude { model = "sonnet"; })
          ];
        };
        yen.host.db.tier = "staging";

        # Style A: active aspect `ai` with child `aspects.claude`, PLUS selector method `.where` on both!
        yen.aspects.ai = {
          at = yen.kinds.host.where { tier = "prod"; };
          tags = "ai";
          aspects.claude = {
            settings.model = yen.types.opt yen.types.str "opus";
            tags = { settings, ... }: "claude:${settings.model}";
          };
        };
        # Selector `.where` on `ai` and `facts.has` on `ai.claude`!
        yen.aspects.ai-parent-sel = {
          at = yen.aspects.ai.where { tier = "prod"; };
          tags = "ai-sel";
        };
        yen.invariants.claude-only-on-prod =
          { H, T }:
          {
            bad = H;
            pos = [
              (yen.facts.has yen.aspects.ai.claude H)
              (yen.facts.host.tier H T)
            ];
            when = [ (T.neq "prod") ];
          };

        # Opt-in aspect emitting directly to `firewall` sink (without `at`) still works!
        yen.aspects.opt-in-fw = {
          firewall.udp = [ 53 ];
        };

        # Style B: namespace `net` with sub-aspect `firewall` (same name as sink!) and `set` (same name as meta!)
        yen.aspects.net.firewall = {
          at = yen.host.web;
          firewall.tcp = [ 80 ];
        };
        yen.aspects.net.set = {
          at = yen.host.web;
          tags = "net-set";
        };
        yen.aspects.has-net-fw = {
          at = yen.aspects.net.firewall.where { tier = "prod"; };
          tags = "net-fw-ref";
        };

        # Cross-file Style A (`user.aspects.gui`) + Style B (`user.gui`)!
        yen.aspects.user = {
          at = yen.host.web;
          tags = "user";
          aspects.gui = {
            at = yen.host.web;
            tags = "user-gui-a";
          };
        };
      }
    )
    (
      { yen, ... }:
      {
        yen.aspects.user.gui = {
          tags = "user-gui-b";
        };
      }
    )
  ];

  nestedAspectReservedStyleA = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host = { };
      yen.host.h1 = { };
      yen.aspects.ai = {
        at = yen.kinds.host;
        aspects.where = {
          at = yen.kinds.host;
        };
      };
    }
  );

  nestedAspectReservedStyleB = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host = { };
      yen.host.h1 = { };
      yen.aspects.net.path = {
        at = yen.kinds.host;
      };
    }
  );

  # A `combine` setting that nothing binds keeps the settings around it.
  settingsCombineUnbound = yen.eval (
    { yen, ... }:
    {
      yen.aspects.a = {
        at = yen.kinds.root;
        settings = {
          alpha = yen.types.opt yen.types.int 1;
          extra = yen.types.combine yen.reduce.flat (yen.types.opt (yen.types.listOf yen.types.str) [ ]);
          zeta = yen.types.opt yen.types.int 26;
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
  nested-settings-merge-and-self-set-rank-and-combine = yes (
    settingsEnhancements.ok
    &&
      settingsEnhancements.out.h1 == {
        net = {
          port = 8443;
          host = "0.0.0.0";
        };
        tags = [
          "root"
          "host-set"
          "host-use"
        ];
      }
  );
  settings-combine-unbound-keeps-siblings = eq settingsCombineUnbound.settings.a.root {
    alpha = 1;
    extra = [ ];
    zeta = 26;
  };
  settings-combine-error-reported = yes (
    !settingsCombineClash.ok && hasCode settingsCombineClash "merge-conflict"
  );
  aspect-leaf-typo-caught = yes (
    !aspectTypoNested.ok
    && hasCode aspectTypoNested "unknown-sink"
    && !aspectTypoScalar.ok
    && hasCode aspectTypoScalar "unknown-sink"
  );
  nested-aspects-style-a-and-b-and-cross-file = yes (
    nestedAspectsFleet.ok
    && b.elem "ai" nestedAspectsFleet.out.tags.web
    && b.elem "claude:sonnet" nestedAspectsFleet.out.tags.web
    && b.elem "ai-sel" nestedAspectsFleet.out.tags.web
    && b.elem "net-set" nestedAspectsFleet.out.tags.web
    && b.elem "net-fw-ref" nestedAspectsFleet.out.tags.web
    && b.elem "user" nestedAspectsFleet.out.tags.web
    && b.elem "user-gui-a" nestedAspectsFleet.out.tags.web
    && b.elem "user-gui-b" nestedAspectsFleet.out.tags.web
    && b.elem { tcp = [ 80 ]; } nestedAspectsFleet.out.firewall.web
    && b.elem { udp = [ 53 ]; } nestedAspectsFleet.out.firewall.web
    && !(nestedAspectsFleet.out.tags ? db)
  );
  nested-aspect-reserved-subname-caught = yes (
    !nestedAspectReservedStyleA.ok
    && hasCode nestedAspectReservedStyleA "name-collision"
    && !nestedAspectReservedStyleB.ok
    && hasCode nestedAspectReservedStyleB "name-collision"
  );
}
