# Model tests: kinds, `extends` inheritance, nested kinds, field/sink refs, `pointing`, `matching`,
# `spawn-stratification`, `derive`, `combine`, implicit root `out`, and `two-answers`.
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

  # Inheritance + ref-only enums + nested kind + derive + pointing + matching!
  fleet = yen.eval (
    {
      yen,
      ...
    }:
    {
      # Data-only enum kinds (ZERO string tags!)
      yen.kinds.gpu = { };
      yen.gpu.nvidia = { };
      yen.gpu.amd = { };

      yen.kinds.env = { };
      yen.env.prod = { };
      yen.env.dev = { };

      yen.kinds.place.fields = {
        env = yen.types.opt yen.kinds.env yen.env.dev;
        fqdn = yen.types.derive yen.types.str (inst: "${inst.name}.lan");
      };

      yen.kinds.machine = {
        extends = yen.kinds.place;
        fields.gpu = yen.types.maybe yen.kinds.gpu;
        sinks.notes = {
          reduce = yen.reduce.list;
          into.out = { machine, notes, ... }: { notes.${machine.name} = notes; };
        };
      };

      yen.kinds.host = {
        extends = yen.kinds.machine;
        spawns = {
          guest = yen.pointing yen.kinds.guest.fields.on yen.guest;
          user = yen.matching yen.kinds.user.fields.hosts yen.user;
        };
        kinds.disk.fields.size = yen.types.int;
      };

      yen.kinds.guest = {
        extends = yen.kinds.machine;
        fields.on = yen.kinds.host;
      };

      yen.kinds.user.fields = {
        hosts = yen.types.opt yen.types.selector yen.at.none;
        shell = yen.types.combine yen.reduce.last (yen.types.opt yen.types.str "bash");
      };

      yen.kinds.root.spawns.host = _: yen.host;

      yen.host.frodo = {
        env = yen.env.prod;
        gpu = yen.gpu.nvidia;
        disk.nvme.size = 1000;
      };
      yen.host.bilbo = {
        env = yen.env.dev;
        fqdn = "custom.bilbo";
      };
      yen.guest.vm1 = {
        on = yen.host.frodo;
        env = yen.env.prod;
      };
      yen.user.alice = {
        hosts = yen.kinds.host.where { env = yen.env.prod; };
      };

      # `at = kinds.machine` matches BOTH `host` and `guest` via `extends`, and `{ machine, place, ... }:` works!
      yen.aspects.describe = {
        at = yen.kinds.machine;
        notes = { machine, place, ... }: "${machine.name}@${place.fqdn}";
      };
      yen.aspects.disk-size = {
        at = yen.kinds.host.disk;
        notes = { disk, ... }: "disk:${disk.name}:${toString disk.size}";
      };
      yen.aspects.check-pure-ref = {
        at = yen.root;
        out.pureInstRef = !(yen.host.frodo ? env) && !(yen.host.frodo ? fqdn);
      };
    }
  );

  # Spawn stratification MUST catch downward axis (`has`) inside `spawns` selector!
  badStrat = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host.spawns.user = yen.matching yen.kinds.user.fields.hosts yen.user;
      yen.kinds.user.fields.hosts = yen.types.selector;
      yen.host.a = { };
      yen.user.bad = {
        hosts = yen.kinds.host.has yen.kinds.user;
      };
    }
  );

  # Multi-file conflict emits `two-answers`
  twoAns = yen.eval [
    ({ yen, ... }: {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host.fields.ip = yen.types.str;
      yen.host.a.ip = "10.0.0.1";
    })
    ({ yen, ... }: {
      yen.host.a.ip = "10.0.0.2";
    })
  ];

  # Cyclic `extends` caught cleanly
  badExtends = yen.eval (
    { yen, ... }:
    {
      yen.kinds.a.extends = yen.kinds.b;
      yen.kinds.b.extends = yen.kinds.a;
    }
  );

  # `a` extends into the `b <-> c` cycle but is not part of it.
  extendsIntoCycle = yen.eval (
    { yen, ... }:
    {
      yen.kinds.a.extends = yen.kinds.b;
      yen.kinds.b.extends = yen.kinds.c;
      yen.kinds.c.extends = yen.kinds.b;
    }
  );

  # Regression: extends deep-merges sink maps (preserves parent `reduce`), `scope.parent.<field>` works,
  # and `yen.types.any` / `outPath` / `legacyPackages` blobs are never forced during EDB/trie walks!
  realWorldRegressions = yen.eval (
    {
      yen,
      ...
    }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.place = {
        fields = {
          tag = yen.types.str;
          channel = yen.types.any;
        };
        sinks.items = {
          reduce = yen.reduce.list;
          allowOrphan = true;
        };
      };
      yen.kinds.host = {
        extends = yen.kinds.place;
        spawns.user = _: yen.user;
        # Adds `into.out` ONLY — must preserve inherited `reduce = yen.reduce.list`!
        sinks.items.into.out = { host, items, ... }: { items.${host.name} = items; };
      };
      yen.kinds.user = { };
      yen.host.web = {
        tag = "prod-web";
        channel = {
          outPath = "/nix/store/fake-nixpkgs";
          legacyPackages.x86_64-linux.boom = b.head [ ];
          ok = 42;
        };
      };
      yen.user.vic = { };
      yen.aspects.read-parent = {
        at = yen.kinds.user;
        items = { scope, ... }: "${scope.parent.tag}:${toString scope.parent.channel.ok}";
      };
    }
  );

  # Per-parent override on a spawned InstRef (`e // { system = s; }`) where `s` is a ScopeView!
  spawnInstRefOverride = yen.eval (
    {
      yen,
      ...
    }:
    {
      yen.kinds.root.spawns.system = _: yen.system;
      yen.kinds.system = {
        fields.pkgs = yen.types.any;
        spawns.env = s: b.mapAttrs (_: e: e // { system = s; }) yen.env;
        sinks.shells = {
          reduce = yen.reduce.merge;
          into.out = { system, shells, ... }: { shells.${system.name} = shells; };
        };
      };
      yen.kinds.env.fields = {
        system = yen.types.maybe yen.kinds.system;
        lang = yen.types.str;
      };
      yen.system.x86_64-linux.pkgs = {
        marker = "linux-pkgs";
      };
      yen.env.rustenv.lang = "rust";
      yen.aspects.mk-shell = {
        at = yen.kinds.env;
        shells = { env, ... }: { ${env.name} = "${env.lang}:${env.system.pkgs.marker}"; };
      };
    }
  );

  # Spawning via `e // { tags = [ "extra" ]; }` on a `combine` field combines instead of clobbering,
  # and a conflicting `combine` reducer (`merge`) surfaces `merge-conflict`!
  spawnInstRefCombine = yen.eval (
    { yen, ... }:
    {
      yen.kinds.svc.fields = {
        tags = yen.types.combine yen.reduce.flat (yen.types.opt (yen.types.listOf yen.types.str) [ ]);
        meta = yen.types.combine yen.reduce.merge (yen.types.opt (yen.types.attrsOf yen.types.int) { });
      };
      yen.kinds.site = {
        spawns.svc = _: {
          api = yen.svc.api // {
            tags = [ "extra" ];
            meta = {
              b = 2;
            };
          };
        };
        sinks.allTags = {
          reduce = yen.reduce.flat;
          into.out = { site, allTags, ... }: { tags.${site.name} = allTags; };
        };
        sinks.allMeta = {
          reduce = yen.reduce.merge;
          into.out = { site, allMeta, ... }: { meta.${site.name} = allMeta; };
        };
      };
      yen.kinds.root.spawns.site = _: yen.site;
      yen.site.eu = { };
      yen.svc.api = {
        tags = [ "base" ];
        meta = {
          a = 1;
        };
      };
      yen.aspects.emit-svc = {
        at = yen.kinds.svc;
        allTags = { svc, ... }: svc.tags;
        allMeta = { svc, ... }: svc.meta;
      };
    }
  );

  spawnInstRefCombineConflict = yen.eval (
    { yen, ... }:
    {
      yen.kinds.svc.fields.meta = yen.types.combine yen.reduce.merge (
        yen.types.opt (yen.types.attrsOf yen.types.int) { }
      );
      yen.kinds.site.spawns.svc = _: {
        api = yen.svc.api // {
          meta = {
            a = 2;
          };
        };
      };
      yen.kinds.root.spawns.site = _: yen.site;
      yen.site.eu = { };
      yen.svc.api.meta.a = 1;
    }
  );

  # A bad field of a declared instance is one error, however many parents spawn the instance.
  spawnedBadField = yen.eval (
    { yen, ... }:
    {
      yen.kinds.svc.fields = {
        port = yen.types.int;
        tags = yen.types.combine yen.reduce.flat (yen.types.opt (yen.types.listOf yen.types.str) [ ]);
      };
      yen.kinds.site.spawns.svc = _: {
        api.tags = [ "edge" ];
        web.port = "eighty";
      };
      yen.kinds.root.spawns = {
        svc = _: yen.svc;
        site = _: yen.site;
      };
      yen.site.eu = { };
      yen.svc.api.port = "http";
      yen.svc.web.port = 80;
    }
  );
  errorsAt = r: from: b.length (b.filter (e: e.from == from) r.errors);

  # Direct selector on `spawns.<target>`: `where { on = yen.at.isNull; }` and `has` stratification error.
  selectorSpawn = yen.eval (
    { yen, ... }:
    {
      yen.kinds.host = {
        spawns.home = yen.pointing yen.kinds.home.fields.on yen.home;
      };
      yen.kinds.home.fields = {
        on = yen.types.maybe yen.kinds.host;
      };
      yen.kinds.root.spawns = {
        host = _: yen.host;
        home = yen.kinds.home.where { on = yen.at.isNull; };
      };
      yen.host.h1 = { };
      yen.home.solo = { };
      yen.home.attached.on = yen.host.h1;
    }
  );

  badSelectorStrat = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root.spawns.home = yen.kinds.home.has yen.kinds.user;
      yen.kinds.home.spawns.user = _: yen.user;
      yen.kinds.user = { };
      yen.home.h = { };
      yen.user.u = { };
    }
  );

  # ScopeView ref field resolution: `host.db.addr`, nested `host.db.cluster.region`, and list of refs
  scopeViewRefTraversal = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.cluster.fields.region = yen.types.str;
      yen.kinds.host.fields = {
        addr = yen.types.str;
        cluster = yen.types.maybe yen.kinds.cluster;
        db = yen.types.maybe yen.kinds.host;
        peers = yen.types.opt (yen.types.listOf yen.kinds.host) [ ];
      };
      yen.cluster.eu.region = "eu-central";
      yen.host.db1 = {
        addr = "10.0.0.10";
        cluster = yen.cluster.eu;
      };
      yen.host.app1 = {
        addr = "10.0.0.11";
        db = yen.host.db1;
        peers = [ yen.host.db1 ];
      };
      yen.aspects.probe = {
        at = yen.host.app1;
        out =
          { host, ... }:
          {
            dbAddr = host.db.addr;
            dbRegion = host.db.cluster.region;
            peerAddr = (b.head host.peers).addr;
            dbKey = host.db._key;
          };
      };
    }
  );
in
{
  fleet-ok = yes fleet.ok;
  extends-matches-host-and-guest = eq fleet.out.notes.vm1 [ "vm1@vm1.lan" ];
  derive-and-override-work = eq fleet.out.notes.bilbo [ "bilbo@custom.bilbo" ];
  nested-kind-uniform-path-and-routing = eq fleet.out.notes.frodo [
    "frodo@frodo.lan"
    "disk:nvme:1000"
  ];
  matching-spawns-alice-only-on-prod = eq (map (s: s.id) (
    b.filter (s: s.kind == [ "user" ]) fleet.scopes
  )) [ "host:frodo/user:alice" ];
  spawn-stratification-caught = yes (hasCode badStrat "spawn-stratification");
  two-answers-caught = yes (hasCode twoAns "two-answers");
  extends-cycle-caught = yes (hasCode badExtends "extends-cycle");
  extends-cycle-names-only-the-loop =
    eq (map (e: e.cycle) (b.filter (e: e.code == "extends-cycle") extendsIntoCycle.errors))
      [
        [
          "b"
          "c"
          "b"
        ]
      ];
  extends-sink-deep-merge-and-parent-view = eq realWorldRegressions.out.items.web [ "prod-web:42" ];
  opaque-any-blob-never-forced = yes realWorldRegressions.ok;
  spawned-instance-errors-reported-once =
    eq
      {
        api = errorsAt spawnedBadField "svc:api";
        web = errorsAt spawnedBadField "svc:web";
      }
      {
        api = 1;
        web = 1;
      };
  spawn-instref-override-preserves-scope-field = yes (
    spawnInstRefOverride.ok
    && spawnInstRefOverride.out.shells.x86_64-linux.rustenv == "rust:linux-pkgs"
    && b.elem [
      "ref"
      "system"
      "system:x86_64-linux/env:rustenv"
      "system"
      "x86_64-linux"
    ] spawnInstRefOverride.facts
  );
  instref-pure-no-data = yes fleet.out.pureInstRef;
  spawn-instref-combine-appends = yes (
    spawnInstRefCombine.ok
    &&
      spawnInstRefCombine.out.tags.eu == [
        "base"
        "extra"
      ]
    &&
      spawnInstRefCombine.out.meta.eu == {
        a = 1;
        b = 2;
      }
  );
  spawn-instref-combine-conflict = yes (
    !spawnInstRefCombineConflict.ok && hasCode spawnInstRefCombineConflict "merge-conflict"
  );
  selector-spawn-filters-by-where =
    eq (b.sort b.lessThan (map (s: s.id) (b.filter (s: s.kind == [ "home" ]) selectorSpawn.scopes)))
      [
        "home:solo"
        "host:h1/home:attached"
      ];
  selector-spawn-stratification-caught = yes (
    !badSelectorStrat.ok && hasCode badSelectorStrat "spawn-stratification"
  );
  scope-view-ref-traversal = eq scopeViewRefTraversal.out {
    dbAddr = "10.0.0.10";
    dbRegion = "eu-central";
    peerAddr = "10.0.0.10";
    dbKey = "inst:host:db1";
  };
}
