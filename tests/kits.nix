# First-class `yen.kits` & `yen.assemblies` tests:
# - Zero per-fleet boilerplate, callable kit refs, role refs in `at` & Datalog `has`
# - Assembly-isolated typed `exports` & `peers.<role>.{all,one,maybe}`
# - Recursive `parts` composition, `role-cardinality`, `unknown-role`, `kit-cycle`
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
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host = {
        fields.addr = yen.types.str;
        sinks.jobs = {
          reduce = yen.reduce.merge;
          into.out = { host, jobs, ... }: { jobs.${host.name} = jobs; };
        };
        sinks.sshd = {
          reduce = yen.reduce.set;
          into.out = { host, sshd, ... }: { sshd.${host.name} = sshd; };
        };
      };

      yen.host.nas1.addr = "10.0.0.10";
      yen.host.nas2.addr = "10.0.0.20";
      yen.host.web.addr = "10.0.0.30";

      # Kit 1: sshd
      yen.kits.sshd.roles.server = {
        min = 1;
        sshd = "enabled";
      };

      # Kit 2: borg (composes `sshd` via `parts` + typed settings + typed isolated exports!)
      yen.kits.borg = {
        roles = {
          server = {
            min = 1;
            max = 1;
            exports.repo = yen.types.str;
            emit = { host, ... }: {
              exports.repo = "borg@${host.addr}";
            };
          };
          client = {
            settings.startAt = yen.types.opt yen.types.str "daily";
            jobs =
              {
                host,
                settings,
                assembly,
                peers,
                ...
              }:
              {
                ${assembly.name} = {
                  repo = "${peers.server.one.exports.repo}:/srv/${host.name}";
                  inherit (settings) startAt;
                };
              };
          };
        };
        parts = { roles, ... }: {
          sshd = yen.kits.sshd {
            server.at = roles.server.at;
          };
        };
      };

      # Two independent assemblies of `borg` on overlapping hosts -> exports MUST stay isolated!
      yen.assemblies.daily = yen.kits.borg {
        server.at = yen.host.nas1;
        client = {
          at = yen.host.web;
          settings.startAt = "02:00";
        };
      };
      yen.assemblies.offsite = yen.kits.borg {
        server.at = yen.host.nas2;
        client.at = yen.host.web;
      };

      # Invariant referencing kit role REF (`yen.kits.borg.roles.server`) directly on H (ZERO `_member`!)
      yen.aspects.export-refs = {
        at = yen.root;
        out.borgServerRef = yen.kits.borg.roles.server;
      };
      yen.invariants.server-has-sshd = { H }: {
        bad = H;
        pos = [
          (yen.facts.kind yen.kinds.host H)
          (yen.facts.has yen.kits.borg.roles.server H)
        ];
        neg = [ (yen.facts.has yen.kits.sshd.roles.server H) ];
      };
    }
  );

  # Role `use` / `drop` / `set` / `invariant` + zero `_member` scopes
  roleControlFleet = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host = {
        fields.okTag = yen.types.opt yen.types.bool true;
        sinks.items = {
          reduce = yen.reduce.list;
          into.out = { host, items, ... }: { items.${host.name} = items; };
        };
      };
      yen.host.a = { };
      yen.host.b = {
        drop = [ yen.aspects.droppedAsp ];
      };

      yen.aspects.usedAsp = {
        settings.label = yen.types.opt yen.types.str "default";
        items = { settings, ... }: "used:${settings.label}";
      };
      yen.aspects.droppedAsp = {
        items = _: "should-be-dropped";
      };

      yen.kits.svc.roles.node = {
        use = [ yen.aspects.usedAsp ];
        set = [ (yen.aspects.usedAsp { label = "from-role-set"; }) ];
        drop = [ yen.aspects.droppedAsp ];
        invariant = { H }: {
          bad = H;
          pos = [
            (yen.facts.has yen.kits.svc.roles.node H)
            (yen.facts.host.okTag H false)
          ];
        };
        items = _: "from-role";
      };

      yen.assemblies.main = yen.kits.svc {
        node.at = yen.kinds.host;
      };
    }
  );

  roleInvariantBroken = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host.fields.okTag = yen.types.opt yen.types.bool true;
      yen.host.badHost.okTag = false;
      yen.kits.svc.roles.node.invariant = { H }: {
        bad = H;
        pos = [
          (yen.facts.has yen.kits.svc.roles.node H)
          (yen.facts.host.okTag H false)
        ];
      };
      yen.assemblies.main = yen.kits.svc { node.at = yen.host.badHost; };
    }
  );

  badRoleInvariantShape = yen.eval (
    { yen, ... }:
    {
      yen.kits.k.roles.r.invariant = "not-a-fn";
      yen.assemblies.a = yen.kits.k { r.at = yen.kinds.root; };
    }
  );

  # Single-role shorthand + typed `slots` + `.bind` + `aspects` + `invariants` + `private`
  selfContainedKitFleet = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host = {
        fields.addr = yen.types.str;
        sinks = {
          cfg = {
            reduce = yen.reduce.list;
            into.out = { host, cfg, ... }: { cfg.${host.name} = cfg; };
          };
          alt = {
            reduce = yen.reduce.list;
            into.out = { host, alt, ... }: { alt.${host.name} = alt; };
          };
        };
      };
      yen.host.h1.addr = "10.0.1.1";

      yen.kits.single = {
        slots = {
          sink = yen.types.sink;
          tag = yen.types.opt yen.types.str "default-tag";
        };
        aspects.helper = {
          emit = [ (yen.emit yen.kits.single.private.sinks.bus "from-kit-aspect") ];
        };
        invariants.no-empty-addr = { H }: {
          bad = H;
          pos = [
            (yen.facts.has yen.kits.single.roles.default H)
            (yen.facts.host.addr H "")
          ];
        };
        private = {
          kinds.secretTag.fields.val = yen.types.str;
          sinks.host.bus = {
            reduce = yen.reduce.list;
            allowOrphan = true;
          };
          aspects.pAsp = {
            emit = [ (yen.emit yen.kits.single.private.sinks.bus "priv-asp") ];
          };
          relations.linked = { H }: {
            head = yen.kits.single.private.relations.linked H;
            pos = [ (yen.facts.has yen.kits.single.roles.default H) ];
          };
          invariants.priv-ok = { H }: {
            bad = H;
            pos = [
              (yen.kits.single.private.relations.linked H)
              (yen.facts.host.addr H "forbidden")
            ];
          };
        };
        use = [
          yen.kits.single.aspects.helper
          yen.kits.single.private.aspects.pAsp
        ];
        settings.port = yen.types.opt yen.types.port 8080;
        emit =
          {
            slots,
            settings,
            sinks,
            ...
          }:
          [
            (yen.emit slots.sink "helper:${slots.tag}")
            (yen.emit slots.sink "port:${toString settings.port}")
            (yen.emit yen.kits.single.private.sinks.bus "priv-role:${
              toString (b.length sinks.${yen.kits.single.private.sinks.bus.__sink.name})
            }")
          ];
      };

      # Test another kit with identical `private` names -> zero collision!
      yen.kits.other = {
        private = {
          kinds.secretTag.fields.val = yen.types.int;
          sinks.host.bus = {
            reduce = yen.reduce.list;
            allowOrphan = true;
          };
          aspects.pAsp = {
            emit = [ (yen.emit yen.kits.other.private.sinks.bus "other-priv") ];
          };
        };
        use = [ yen.kits.other.private.aspects.pAsp ];
      };

      yen.assemblies.s1 =
        yen.kits.single.bind
          {
            sink = yen.kinds.host.sinks.cfg;
            tag = "v1";
          }
          {
            at = yen.host.h1;
            settings.port = 9090;
          };
      yen.assemblies.s2 = yen.kits.single {
        bind = {
          sink = yen.kinds.host.sinks.alt;
        };
        default = {
          at = yen.host.h1;
        };
      };
      yen.assemblies.o1 = yen.kits.other { at = yen.host.h1; };
    }
  );

  slotMissingErr = yen.eval (
    { yen, ... }:
    {
      yen.kits.k = {
        slots.req = yen.types.str;
      };
      yen.assemblies.a = yen.kits.k { at = yen.kinds.root; };
    }
  );

  slotTypeMismatchErr = yen.eval (
    { yen, ... }:
    {
      yen.kits.k = {
        slots.port = yen.types.port;
      };
      yen.assemblies.a = yen.kits.k.bind { port = "not-a-port"; } { at = yen.kinds.root; };
    }
  );

  slotUnknownErr = yen.eval (
    { yen, ... }:
    {
      yen.kits.k = {
        slots.port = yen.types.opt yen.types.port 80;
      };
      yen.assemblies.a = yen.kits.k.bind { prot = 80; } { at = yen.kinds.root; };
    }
  );

  # Stage 2 pure `provides.fields` (`graphs.topo` DAG + `combine` + `data-provider-cycle` + `bad-provider`)
  providesFieldsFleet = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host = {
        fields = {
          base = yen.types.str;
          step1 = yen.types.str;
          step2 = yen.types.str;
          tags = yen.types.combine yen.reduce.flat (yen.types.opt (yen.types.listOf yen.types.str) [ ]);
        };
        sinks.outData = {
          reduce = yen.reduce.merge;
          into.out = { host, outData, ... }: { data.${host.name} = outData; };
        };
      };
      yen.host.h1 = {
        base = "root";
        tags = [ "explicit" ];
      };

      yen.kits.prov.roles = {
        p1 = {
          provides.fields = {
            step1 = { base, name, ... }: "${base}:${name}";
            tags = _: [ "from-p1" ];
          };
        };
        p2 = {
          provides.fields = {
            step2 = {
              reads = [ yen.kinds.host.fields.step1 ];
              value = { inst, ... }: "${inst.step1}->step2";
            };
            tags = _: [ "from-p2" ];
          };
          outData = { host, ... }: {
            inherit (host) step1 step2 tags;
          };
        };
      };

      yen.assemblies.main = yen.kits.prov {
        p1.at = yen.kinds.host;
        p2.at = yen.kinds.host;
      };
    }
  );

  providesCycleErr = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host.fields = {
        a = yen.types.str;
        b = yen.types.str;
      };
      yen.host.h1 = { };
      yen.kits.cyc.roles.r.provides.fields = {
        a = { b, ... }: "a:${b}";
        b = { a, ... }: "b:${a}";
      };
      yen.assemblies.c = yen.kits.cyc { r.at = yen.kinds.host; };
    }
  );

  badProviderErr = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host = {
        fields.x = yen.types.str;
        spawns.user = _: yen.user;
      };
      yen.kinds.user = { };
      yen.host.h1 = { };
      yen.kits.bad.roles.r = {
        provides.fields.x = _: "nope";
      };
      yen.assemblies.b = yen.kits.bad {
        r.at = yen.kinds.host.has yen.kinds.user;
      };
    }
  );

  # Cardinality violation (`min = 1, max = 1`, got 2 servers)
  badCard = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host = { };
      yen.host.a = { };
      yen.host.b = { };
      yen.kits.oneServer.roles.server = {
        min = 1;
        max = 1;
      };
      yen.assemblies.bad = yen.kits.oneServer { server.at = yen.kinds.host; };
    }
  );

  # Unknown role name caught
  badRole = yen.eval (
    { yen, ... }:
    {
      yen.kits.k.roles.server = { };
      yen.assemblies.bad = yen.kits.k { servr.at = yen.kinds.root; };
    }
  );

  # Kit `parts` cycle caught
  kitCycle = yen.eval (
    { yen, ... }:
    {
      yen.kits.a = {
        roles.r = { };
        parts = _: { p = yen.kits.b { r.at = yen.kinds.root; }; };
      };
      yen.kits.b = {
        roles.r = { };
        parts = _: { p = yen.kits.a { r.at = yen.kinds.root; }; };
      };
      yen.assemblies.loop = yen.kits.a { r.at = yen.kinds.root; };
    }
  );
in
{
  fleet-ok = yes fleet.ok;
  isolated-exports-both-assemblies = eq fleet.out.jobs.web {
    daily = {
      repo = "borg@10.0.0.10:/srv/web";
      startAt = "02:00";
    };
    offsite = {
      repo = "borg@10.0.0.20:/srv/web";
      startAt = "daily";
    };
  };
  parts-activated-sshd-on-both-servers = eq fleet.out.sshd {
    nas1 = [ "enabled" ];
    nas2 = [ "enabled" ];
  };
  role-invariant-passed = yes fleet.check.ok;
  zero-member-scopes = yes (
    !(b.any (s: s.kind == [ "_member" ] || b.match ".*_member.*" s.id != null) fleet.scopes)
    && !(b.any (f: b.elem "_member" f) fleet.facts)
  );
  has-role-ref-directly-on-host = yes (
    (fleet.explain fleet.out.borgServerRef "host:nas1").active
    && !(fleet.explain fleet.out.borgServerRef "host:web").active
  );
  role-use-set-drop-invariant-work = yes (
    roleControlFleet.ok
    && roleControlFleet.check.ok
    &&
      roleControlFleet.out.items.a == [
        "used:from-role-set"
        "from-role"
      ]
    &&
      roleControlFleet.out.items.b == [
        "used:from-role-set"
        "from-role"
      ]
  );
  role-invariant-catches-violation-with-cert = yes (
    !roleInvariantBroken.ok
    && !roleInvariantBroken.check.ok
    && roleInvariantBroken.check.certified
    && b.length roleInvariantBroken.check.violations == 1
  );
  role-invariant-bad-shape = yes (hasCode badRoleInvariantShape "invariant-data");
  self-contained-kit-shorthand-slots-aspects-private = yes (
    selfContainedKitFleet.ok
    && selfContainedKitFleet.check.ok
    &&
      b.sort b.lessThan selfContainedKitFleet.out.cfg.h1 == [
        "helper:v1"
        "port:9090"
      ]
    &&
      b.sort b.lessThan selfContainedKitFleet.out.alt.h1 == [
        "helper:default-tag"
        "port:8080"
      ]
    && !(selfContainedKitFleet.inventory ? _kit_single_secretTag)
    && !(selfContainedKitFleet.aspects or { } ? pAsp)
  );
  slot-missing-caught = yes (hasCode slotMissingErr "slot-missing");
  slot-type-mismatch-caught = yes (hasCode slotTypeMismatchErr "slot-type-mismatch");
  slot-unknown-caught = yes (hasCode slotUnknownErr "unknown-field");
  provides-fields-dag-and-combine = eq providesFieldsFleet.out.data.h1 {
    step1 = "root:h1";
    step2 = "root:h1->step2";
    tags = [
      "explicit"
      "from-p1"
      "from-p2"
    ];
  };
  provides-fields-cycle-caught = yes (hasCode providesCycleErr "data-provider-cycle");
  bad-provider-selector-caught = yes (hasCode badProviderErr "bad-provider");
  cardinality-caught = yes (hasCode badCard "role-cardinality");
  unknown-role-caught = yes (hasCode badRole "unknown-role");
  kit-cycle-caught = yes (hasCode kitCycle "kit-cycle");
}
