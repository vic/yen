# Cycle.js reactive fixpoint & interception tests:
# - `cycle = sources: sinks` with Tree Driver (`tree.select` + `sinks.tree` + `reads`)
# - `yen.cycle.wrap`, `interceptTree` (env isolation!), `isolateSink`, `redirect`, `wall` + `passUp`
# - Kind-level `intercept` and `wall`
# - Structural dedup (static values across 3 scopes arrive 3 times with ZERO dummy args)
# - `raw = true` / `yen.lit` raw functions (nixpkgs overlay pattern) & `__functionArgs` partial apply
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

  # 1. Cycle.js Tree Driver + reactive fixpoint + `interceptTree` env isolation + `wall` + `redirect`!
  reactiveFleet = yen.eval (
    {
      yen,
      ...
    }:
    {
      yen.kinds.env = {
        spawns.host = yen.pointing yen.kinds.host.fields.env yen.host;
        # Cycle.js Tree Driver interceptor on `env`: scopes ANY `{ instances = host; }` query to THIS env!
        intercept = [
          (yen.cycle.interceptTree {
            onResponse =
              req: ans:
              if b.isAttrs req && req ? instances && b.isList ans then
                b.filter (h: h.env != null && h.env.name == "prod") ans
              else
                ans;
          })
        ];
      };

      yen.kinds.host = {
        fields.env = yen.types.maybe yen.kinds.env;
        spawns = {
          guest = yen.pointing yen.kinds.guest.fields.on yen.guest;
          home = yen.pointing yen.kinds.home.fields.on yen.home;
        };
        sinks = {
          bridges = {
            reduce = yen.reduce.list;
            into.out = { host, bridges, ... }: { bridges.${host.name} = bridges; };
          };
          ports = {
            reduce = yen.reduce.set;
            into.out = { host, ports, ... }: { ports.${host.name} = ports; };
          };
          overlays = {
            raw = true;
            reduce = yen.reduce.list;
            into.out = { host, overlays, ... }: { overlayCount.${host.name} = b.length overlays; };
          };
          vmConfigs = {
            reduce = yen.reduce.list;
            into.out = { host, vmConfigs, ... }: { vmConfigs.${host.name} = vmConfigs; };
          };
          constantCount = {
            reduce = yen.reduce.list;
            into.out = { host, constantCount, ... }: { consts.${host.name} = constantCount; };
          };
          nixos = {
            reduce = yen.reduce.modules;
            into.out = { host, nixos, ... }: { nixosMods.${host.name} = nixos; };
          };
        };
      };

      # `guest` intercepts its own `nixos` sink and redirects it to parent host's `vmConfigs`!
      yen.kinds.guest = {
        fields.on = yen.kinds.host;
        intercept = [
          (yen.cycle.redirect yen.kinds.host.sinks.nixos yen.kinds.host.sinks.vmConfigs (
            ctx: val: {
              vm = ctx.scope.name;
              cfg = val;
            }
          ))
        ];
      };

      # `home` has `yen.cycle.wall [ yen.kinds.root.sinks.out ]`: blocks `ports` from leaking to host!
      yen.kinds.home = {
        fields.on = yen.kinds.host;
        intercept = [ (yen.cycle.wall [ yen.kinds.root.sinks.out ]) ];
        sinks.homeCfg = {
          reduce = yen.reduce.list;
          into.out = { home, homeCfg, ... }: { homes.${home.name} = homeCfg; };
        };
      };

      yen.kinds.root.spawns.env = _: yen.env;

      yen.env.prod = { };
      yen.env.dev = { };
      yen.host.web = {
        env = yen.env.prod;
      };
      yen.host.api = {
        env = yen.env.prod;
      };
      yen.host.sandbox = {
        env = yen.env.dev;
      };
      yen.guest.g1 = {
        on = yen.host.web;
      };
      yen.guest.g2 = {
        on = yen.host.web;
      };
      yen.home.vicHome = {
        on = yen.host.web;
      };

      # Reactive `cycle` aspect asking Tree Driver for guest children AND all host instances!
      yen.aspects.vm-bridges = {
        at = yen.kinds.host.has yen.kinds.guest;
        cycle =
          { tree, ... }:
          {
            bridges = yen.many (map (g: "br-${g.name}") (tree.children yen.kinds.guest));
            out.prodVisible = map (h: h.name) (tree.instances yen.kinds.host);
          };
      };

      # Guest emits to `nixos` -> intercepted & redirected to `vmConfigs`!
      yen.aspects.guest-svc = {
        at = yen.kinds.guest;
        nixos = { guest, ... }: "svc-${guest.name}";
        # Static constant emitted by 2 guests -> structural dedup delivers BOTH (zero dummy args!)
        constantCount = "ping";
      };

      # Home emits `homeCfg` (lands on home) AND `ports` (blocked by `home.wall` -> NEVER leaks to host!)
      yen.aspects.home-stuff = {
        at = yen.kinds.home;
        homeCfg = "my-home";
        ports = 9999;
      };

      # Aspect with `wrap` middleware transforming outgoing `ports`!
      yen.aspects.web-port = {
        at = yen.host.web;
        ports = 80;
        wrap = [
          (yen.cycle.isolateSink yen.kinds.host.sinks.ports (_: p: p + 8000))
        ];
      };

      # Raw overlay function passed verbatim (`raw = true`) — NEVER invoked by Yen arg filler!
      yen.aspects.my-overlay = {
        at = yen.host.web;
        overlays = final: prev: { hello = prev; };
      };

      # Partial arg filling: fills `host` from Yen, leaves `pkgs` open in `__functionArgs` for NixOS!
      yen.aspects.partial-mod = {
        at = yen.host.web;
        nixos = { host, pkgs, ... }: {
          hostName = host.name;
          hasPkgs = pkgs.ok;
        };
      };
    }
  );

  # Verify partial module functor actually works like `nixpkgs.lib.evalModules` expects!
  partialMod = b.head (b.head reactiveFleet.out.nixosMods.web).imports;

  # Legacy `cycle` `tree = [ ... ]` echo fails closed with `unknown-sink` + migration guidance,
  # while `tree.select { bogusRequest = true; }` returns `null` safely.
  legacyTreeEcho = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host = { };
      yen.host.h1 = { };
      yen.aspects.bad = {
        at = yen.kinds.host;
        cycle = _: { tree = [ { instances = yen.kinds.host; } ]; };
      };
    }
  );

  unknownTreeSelect = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host = { };
      yen.host.h1 = { };
      yen.aspects.probe = {
        at = yen.kinds.host;
        cycle =
          { tree, ... }:
          {
            out.bogusAns = tree.select { bogusRequest = true; };
          };
      };
    }
  );

  # Regression: ONE aspect emitting to TWO `yen.reduce.modules` sinks forwarded into one target
  # must produce DISTINCT `key`s so NixOS/HM module dedup keeps BOTH modules!
  multiSinkMod = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root.spawns.user = _: yen.user;
      yen.kinds.user.sinks = {
        homeManager = {
          reduce = yen.reduce.modules;
          into.out = { user, homeManager, ... }: { mods.${user.name} = homeManager; };
        };
        homeLinux = {
          reduce = yen.reduce.modules;
          into.homeManager = { homeLinux, ... }: { imports = homeLinux; };
        };
      };
      yen.user.vic = { };
      yen.aspects.terminal = {
        at = yen.kinds.user;
        homeManager.base = true;
        homeLinux.linuxOnly = true;
      };
    }
  );

  collectKeys =
    ms:
    b.concatMap (
      m:
      (if b.isAttrs m && m ? key then [ m.key ] else [ ])
      ++ (if b.isAttrs m && m ? imports then collectKeys m.imports else [ ])
    ) ms;

  multiSinkKeys = collectKeys multiSinkMod.out.mods.vic;

  # Regression: TWO child scopes (`user:alice`, `user:bob`) forwarding via `intoParent` into a
  # `yen.reduce.modules` sink on the same parent host must produce DISTINCT module `key`s so
  # `nixpkgs.lib.evalModules` keeps BOTH users instead of deduplicating the second user away!
  multiChildIntoParent = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host = {
        spawns.user = _: yen.user;
        sinks.os = {
          reduce = yen.reduce.modules;
          into.out = { host, os, ... }: { osMods.${host.name} = os; };
        };
      };
      yen.kinds.user.sinks.hm = {
        reduce = yen.reduce.modules;
        intoParent.os = { user, hm, ... }: { users.${user.name} = hm; };
      };
      yen.host.h1 = { };
      yen.user.alice = { };
      yen.user.bob = { };
      yen.aspects.base-hm = {
        at = yen.kinds.user;
        hm.ok = true;
      };
    }
  );

  multiChildOsKeys = map (m: m.key) multiChildIntoParent.out.osMods.h1;

  # `isolateSource` names a sink by its ref; a string fails with `not-a-sink-ref` on the `errors` sink.
  isolateSourceFleet = yen.eval (
    {
      yen,
      ...
    }:
    {
      yen.kinds.box.sinks.ports.reduce = yen.reduce.list;
      yen.queries.isolate.answer =
        _:
        (seen: src: {
          byRef = seen (yen.cycle.isolateSource yen.kinds.box.sinks.ports (ps: ps ++ [ 2 ])) src;
          byString = seen (yen.cycle.isolateSource "ports" (ps: ps ++ [ 2 ])) src;
        })
          (
            mw:
            yen.cycle.apply mw (s: {
              inherit (s) ports;
            })
          )
          {
            ports = [ 1 ];
            sinks.ports = [ 1 ];
          };
    }
  );

  # Regression: `targets.<k>.<n>.module` with empty `darwin` + populated `nixos` + `hm`,
  # `yen.types.record` (validation + secret redaction), nested `settings`, and `{ active = true; }`.
  myActive = {
    active = true;
  };

  coreFeaturesRes = yen.eval (
    {
      yen,
      ...
    }:
    {
      yen.kinds.host = {
        fields.endpoints = yen.types.opt (yen.types.listOf (
          yen.types.record {
            inherit (yen.types) port;
            token = yen.types.secret yen.types.str;
          }
        )) [ ];
        sinks = {
          nixos.reduce = yen.reduce.modules;
          darwin.reduce = yen.reduce.modules;
          hm.reduce = yen.reduce.modules;
        };
      };
      yen.kinds.root.spawns.host = _: yen.host;
      yen.host.box.endpoints = [
        {
          port = 443;
          token = "secret-xyz";
        }
      ];
      yen.aspects.web-tls = {
        at = yen.host.box;
        settings.tls.port = yen.types.opt yen.types.port 8443;
        nixos = { settings, ... }: { port = settings.tls.port; };
      };
      yen.aspects.tagger = {
        at = yen.host.box;
        cycle =
          { tree, ... }:
          {
            out.activeOnBox = tree.select myActive;
          };
      };
      yen.host.box.use = [ (yen.aspects.web-tls { tls.port = 9443; }) ];
    }
  );

  badRecordRes = yen.eval (
    {
      yen,
      ...
    }:
    {
      yen.kinds.host.fields.cfg = yen.types.record {
        inherit (yen.types) port;
      };
      yen.kinds.root.spawns.host = _: yen.host;
      yen.host.bad.cfg = {
        prot = 80;
      };
    }
  );

  # Kind boundaries see each element of `yen.many`, never the `many` wrapper.
  manyAtBoundary = yen.eval (
    { yen, ... }:
    {
      yen.kinds.host = {
        spawns.t = yen.pointing yen.kinds.t.fields.on yen.t;
        sinks = {
          rules = {
            reduce = yen.reduce.list;
            into.out = { rules, ... }: { inherit rules; };
          };
          moved = {
            reduce = yen.reduce.list;
            into.out = { moved, ... }: { inherit moved; };
          };
          src.reduce = yen.reduce.list;
        };
      };
      yen.kinds.t = {
        fields.on = yen.kinds.host;
        intercept = [
          (yen.cycle.onBoundary (
            _: e:
            if b.isAttrs e.value then
              e
              // {
                value = e.value // {
                  stamped = true;
                };
              }
            else
              e
          ))
          (yen.cycle.redirect yen.kinds.host.sinks.src yen.kinds.host.sinks.moved (_: v: v.n))
        ];
      };
      yen.kinds.root.spawns.host = _: yen.host;
      yen.host.h = { };
      yen.t.a.on = yen.host.h;
      # Read by nobody and crossing no boundary: routing must not force it (a missing flake input).
      yen.kinds.host.sinks.unread = {
        reduce = yen.reduce.list;
        allowOrphan = true;
      };
      yen.aspects.lazy-input = {
        at = yen.kinds.host;
        unread = { }.missing-flake-input;
      };
      yen.aspects.emits = {
        at = yen.kinds.t;
        rules = yen.many [
          { n = 1; }
          { n = 2; }
        ];
        src = yen.many [
          { n = 3; }
          { n = 4; }
        ];
      };
      yen.kits.k.roles.r.rules = yen.many [
        { n = 5; }
        { n = 6; }
      ];
      yen.assemblies.kk = yen.kits.k { r.at = yen.t.a; };
    }
  );

  # 1) `yen.cycle.block` blocks listed sinks while allowing open-world custom root sinks (`out`, `customRootSink`).
  # 2) `SinkRef` identity disambiguation (`user.sinks.ports` vs `host.sinks.ports`; `host <: machine` matches `machine.sinks.os`).
  # 3) Symmetric `isolateSink` + `filterSink` inside `kind.intercept` boundary.
  # 4) `emit = [ (yen.emit sinkRef val) ]` transformed by `wrap = [ (yen.cycle.isolateSink sinkRef ...) ]`.
  # 5) Direct `tree.instances` / `tree.children` in `cycle` without `tree = [ ... ]`, working with `interceptTree`.
  boundaryAndSinkIdentityFleet = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root = {
        sinks.customRootSink = {
          reduce = yen.reduce.list;
          into.out = { customRootSink, ... }: { customRoot = customRootSink; };
        };
        spawns = {
          env = _: yen.env;
          user = _: yen.user;
        };
      };
      yen.kinds.env = {
        spawns.host = yen.pointing yen.kinds.host.fields.env yen.host;
        intercept = [
          (yen.cycle.interceptTree {
            onResponse =
              req: ans:
              if b.isAttrs req && req ? instances && b.isList ans then
                b.filter (h: h.env != null && h.env.name == "prod") ans
              else
                ans;
          })
        ];
      };
      yen.kinds.machine = {
        fields.env = yen.types.maybe yen.kinds.env;
        sinks = {
          os = {
            reduce = yen.reduce.list;
            into.out = { machine, os, ... }: { os.${machine.name} = os; };
          };
          nums = {
            reduce = yen.reduce.list;
            into.out = { machine, nums, ... }: { nums.${machine.name} = nums; };
          };
        };
      };
      yen.kinds.host = {
        extends = yen.kinds.machine;
        spawns.guest = yen.pointing yen.kinds.guest.fields.on yen.guest;
        sinks.ports = {
          reduce = yen.reduce.set;
          into.out = { host, ports, ... }: { hostPorts.${host.name} = ports; };
        };
      };
      yen.kinds.guest = {
        fields.on = yen.kinds.host;
        intercept = [
          # `machine.sinks.os` MUST block `host` (since `host <: machine`)!
          (yen.cycle.block [ yen.kinds.machine.sinks.os ])
          # Symmetric `filterSink` + `isolateSink` at boundary!
          (yen.cycle.filterSink yen.kinds.host.sinks.nums (_: n: n > 0))
          (yen.cycle.isolateSink yen.kinds.host.sinks.nums (_: n: n * 10))
        ];
      };
      yen.kinds.user = {
        spawns.sub = yen.pointing yen.kinds.sub.fields.on yen.sub;
        sinks.ports = {
          reduce = yen.reduce.set;
          into.out = { user, ports, ... }: { userPorts.${user.name} = ports; };
        };
      };
      yen.kinds.sub = {
        fields.on = yen.kinds.user;
        # Blocking `host.sinks.ports` MUST NOT block `user.sinks.ports`!
        intercept = [ (yen.cycle.block [ yen.kinds.host.sinks.ports ]) ];
      };

      yen.env.prod = { };
      yen.env.dev = { };
      yen.host.web.env = yen.env.prod;
      yen.host.sandbox.env = yen.env.dev;
      yen.guest.g1.on = yen.host.web;
      yen.user.alice = { };
      yen.sub.s1.on = yen.user.alice;

      yen.aspects.guest-emits = {
        at = yen.kinds.guest;
        os = "blocked-os";
        customRootSink = "allowed-custom";
        out.passed = true;
        nums = yen.many [
          (-5)
          2
          3
        ];
      };
      yen.aspects.sub-emits = {
        at = yen.kinds.sub;
        ports = 443;
        wrap = [
          # Isolating `host.sinks.ports` MUST NOT transform `user.sinks.ports`!
          (yen.cycle.isolateSink yen.kinds.host.sinks.ports (_: p: p + 1000))
        ];
      };
      yen.aspects.web-emit-wrapped = {
        at = yen.host.web;
        emit = [ (yen.emit yen.kinds.host.sinks.ports 22) ];
        wrap = [
          (yen.cycle.isolateSink yen.kinds.host.sinks.ports (_: p: p + 8000))
        ];
      };
      yen.aspects.direct-tree-probe = {
        at = yen.host.web;
        cycle =
          { tree, ... }:
          {
            # Direct `tree.children` and `tree.instances` WITHOUT `tree = [ ... ]` echo!
            out.directGuests = map (g: g.name) (tree.children yen.kinds.guest);
            out.directProdHosts = map (h: h.name) (tree.instances yen.kinds.host);
          };
      };
    }
  );

  # 2. Contextual `into` / `intoParent` (`{ at; emit; wrap?; }`) + `parent` in `sources`
  #    + non-shadowing of `pkgs` + callable `__functor` partial arg filling!
  intoAtFleet = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root = {
        spawns.site = _: yen.site;
        sinks.out.reduce = yen.reduce.merge;
      };
      yen.kinds.site = {
        fields.region = yen.types.str;
        spawns.host = _: yen.host;
      };
      yen.kinds.host = {
        spawns.guest = yen.pointing yen.kinds.guest.fields.on yen.guest;
        sinks = {
          pkgs = {
            reduce = yen.reduce.list;
            allowOrphan = true;
          };
          svc = {
            reduce = yen.reduce.list;
            into.nixos = {
              at = yen.kinds.host.has yen.kinds.guest;
              emit =
                {
                  host,
                  parent,
                  svc,
                  ...
                }:
                {
                  fromHost = host.name;
                  inherit (parent) region;
                  items = svc;
                };
              wrap = [
                (yen.cycle.isolateSink yen.kinds.host.sinks.nixos (_: v: v // { wrapped = true; }))
              ];
            };
          };
          nixos = {
            reduce = yen.reduce.modules;
            into.out = { host, nixos, ... }: { nixosByHost.${host.name} = nixos; };
          };
        };
      };
      yen.kinds.guest = {
        fields.on = yen.kinds.host;
        sinks.parentProbe = {
          reduce = yen.reduce.list;
          intoParent.nixos = {
            at = yen.kinds.guest;
            emit =
              {
                guest,
                parent,
                parentProbe,
                ...
              }:
              {
                fromGuest = guest.name;
                parentHost = parent.name;
                vals = parentProbe;
              };
          };
        };
      };
      yen.site.eu.region = "eu-central";
      yen.host.withGuest = { };
      yen.host.noGuest = { };
      yen.guest.vm1.on = yen.host.withGuest;

      yen.aspects.emits = {
        at = yen.kinds.host;
        svc = "nginx";
        pkgs = "sink-pkgs-val";
        nixos = {
          __functor =
            _:
            {
              host,
              pkgs,
              sinks,
              ...
            }:
            {
              h = host.name;
              p = pkgs;
              sinkPkgs = sinks.pkgs;
            };
        };
      };
      yen.aspects.guest-emits = {
        at = yen.kinds.guest;
        parentProbe = "gp";
      };
    }
  );

  intoAtBadMissingEmit = yen.eval (
    { yen, ... }:
    {
      yen.kinds.host.sinks = {
        a.reduce = yen.reduce.list;
        a.into.b = {
          at = yen.kinds.host;
        };
        b.reduce = yen.reduce.list;
      };
    }
  );

  intoAtBadNotSelector = yen.eval (
    { yen, ... }:
    {
      yen.kinds.host.sinks = {
        a.reduce = yen.reduce.list;
        a.into.b = {
          at = "not-a-selector";
          emit = _: 1;
        };
        b.reduce = yen.reduce.list;
      };
    }
  );

  functorModOnWithGuest =
    b.head
      (b.head (
        b.filter (
          m: b.any (imp: b.isAttrs imp && imp ? __functor) m.imports
        ) intoAtFleet.out.nixosByHost.withGuest
      )).imports;

  # Regression: SinkRef canonical `declaredOn` matching across inheritance hierarchies + local vs boundary `kind.intercept`:
  # - `guest` and `host` (and `mac`) share `machine.sinks.fw` / `machine.sinks.nixos` (`declaredOn = "machine"`).
  # - `guest.intercept` using `guest.sinks.fw` (received on `guest`) and `guest.sinks.nixos` (redirected to `host.sinks.containers`
  #   with `{ guest, ... }`) runs ONCE in `after` without double-firing on both `guest` and child `svc` emissions.
  # - `home` on `mac` blocking `host.sinks.nixos` blocks `mac.sinks.nixos` via shared `declaredOn = "machine"`.
  # - `user.sinks.ports` (`declaredOn = "user"`) and `host.sinks.ports` (`declaredOn = "host"`) stay disambiguated.
  inheritedSinkRefFleet = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root.spawns = {
        host = _: yen.host;
        mac = _: yen.mac;
        user = _: yen.user;
      };
      yen.kinds.machine.sinks = {
        fw = {
          reduce = yen.reduce.list;
          allowOrphan = true;
        };
        nixos = {
          reduce = yen.reduce.list;
          allowOrphan = true;
          into.out =
            { machine, nixos, ... }: if nixos == [ ] then { } else { nixosByMachine.${machine.name} = nixos; };
        };
      };
      yen.kinds.host = {
        extends = yen.kinds.machine;
        spawns.guest = yen.pointing yen.kinds.guest.fields.on yen.guest;
        sinks = {
          containers = {
            reduce = yen.reduce.merge;
            into.out =
              { host, containers, ... }:
              if containers == { } then { } else { containers.${host.name} = containers; };
          };
          ports = {
            reduce = yen.reduce.set;
            into.out = { host, ports, ... }: { hostPorts.${host.name} = ports; };
          };
        };
      };
      yen.kinds.guest = {
        extends = yen.kinds.machine;
        fields.on = yen.kinds.host;
        spawns.svc = yen.pointing yen.kinds.svc.fields.on yen.svc;
        sinks.fw.into.out = { guest, fw, ... }: { guestFw.${guest.name} = fw; };
        intercept = [
          (yen.cycle.isolateSink yen.kinds.guest.sinks.fw (_: p: p + 10000))
          (yen.cycle.redirect yen.kinds.guest.sinks.nixos yen.kinds.host.sinks.containers (
            { guest, ... }:
            cfg: {
              ${guest.name} = cfg;
            }
          ))
        ];
      };
      yen.kinds.svc.fields.on = yen.kinds.guest;
      yen.kinds.mac = {
        extends = yen.kinds.machine;
        spawns.home = yen.pointing yen.kinds.home.fields.on yen.home;
      };
      yen.kinds.home = {
        fields.on = yen.kinds.mac;
        intercept = [ (yen.cycle.block [ yen.kinds.host.sinks.nixos ]) ];
      };
      yen.kinds.user = {
        spawns.sub = yen.pointing yen.kinds.sub.fields.on yen.sub;
        sinks.ports = {
          reduce = yen.reduce.set;
          into.out = { user, ports, ... }: { userPorts.${user.name} = ports; };
        };
      };
      yen.kinds.sub = {
        fields.on = yen.kinds.user;
        intercept = [ (yen.cycle.block [ yen.kinds.host.sinks.ports ]) ];
      };

      yen.host.nas = { };
      yen.guest.gitea.on = yen.host.nas;
      yen.svc.worker.on = yen.guest.gitea;
      yen.mac.m1 = { };
      yen.home.h1.on = yen.mac.m1;
      yen.user.alice = { };
      yen.sub.s1.on = yen.user.alice;

      yen.aspects.guest-app = {
        at = yen.kinds.guest;
        fw = 3000;
        nixos = {
          enable = true;
        };
      };
      yen.aspects.svc-app = {
        at = yen.kinds.svc;
        fw = 4000;
      };
      yen.aspects.home-app = {
        at = yen.kinds.home;
        nixos = "leaked-nixos";
        out.homeOk = true;
      };
      yen.aspects.sub-app = {
        at = yen.kinds.sub;
        ports = 2222;
        wrap = [
          (yen.cycle.isolateSink yen.kinds.host.sinks.ports (_: p: p + 9000))
        ];
      };
    }
  );
in
{
  # aspect (n 1, 2) and kit role (n 5, 6) emissions, each stamped at the `t` boundary
  boundary-sees-each-many-element =
    eq
      {
        rules = b.sort (x: y: x.n < y.n) manyAtBoundary.out.rules;
        inherit (manyAtBoundary.out) moved;
      }
      {
        rules =
          map
            (n: {
              inherit n;
              stamped = true;
            })
            [
              1
              2
              5
              6
            ];
        moved = [
          3
          4
        ];
      };
  reactive-ok = yes reactiveFleet.ok;
  tree-children-bridges = eq reactiveFleet.out.bridges.web [
    "br-g1"
    "br-g2"
  ];
  tree-intercept-scoped-to-prod = eq reactiveFleet.out.prodVisible [
    "api"
    "web"
  ];
  graph-omits-retired-reads = no (reactiveFleet.graph ? reads);
  redirect-guest-nixos-to-vmconfigs = eq reactiveFleet.out.vmConfigs.web [
    {
      vm = "g1";
      cfg = "svc-g1";
    }
    {
      vm = "g2";
      cfg = "svc-g2";
    }
  ];
  structural-dedup-keeps-both-static-pings = eq reactiveFleet.out.consts.web [
    "ping"
    "ping"
  ];
  wall-blocks-home-port-from-host = eq (reactiveFleet.out.ports.web or [ ]) [ 8080 ];
  wall-allows-home-out-passup = eq reactiveFleet.out.homes.vicHome [ "my-home" ];
  wrap-isolate-sink-shifted-port = eq reactiveFleet.out.ports.web [ 8080 ];
  raw-overlay-not-invoked = eq reactiveFleet.out.overlayCount.web 1;
  partial-mod-preserves-pkgs-arg = eq (b.attrNames partialMod.__functionArgs) [ "pkgs" ];
  partial-mod-evaluates-cleanly = eq (partialMod { pkgs.ok = true; }) {
    hostName = "web";
    hasPkgs = true;
  };
  legacy-tree-echo-fails-with-migration-fix = yes (
    !legacyTreeEcho.ok
    && hasCode legacyTreeEcho "unknown-sink"
    && b.any (
      e: e.code == "unknown-sink" && b.match ".*tree\\.instances.*tree\\.select.*" (e.fix or "") != null
    ) legacyTreeEcho.errors
  );
  unknown-tree-select-is-null = yes (unknownTreeSelect.ok && unknownTreeSelect.out.bogusAns == null);
  reduce-modules-multi-sink-distinct-keys = yes (
    multiSinkMod.ok
    && b.length multiSinkKeys == 3
    && b.elemAt multiSinkKeys 0 != b.elemAt multiSinkKeys 1
    && b.elemAt multiSinkKeys 0 != b.elemAt multiSinkKeys 2
    && b.elemAt multiSinkKeys 1 != b.elemAt multiSinkKeys 2
  );
  multi-child-intoparent-distinct-module-keys = yes (
    multiChildIntoParent.ok
    && b.length multiChildOsKeys == 2
    && b.elemAt multiChildOsKeys 0 != b.elemAt multiChildOsKeys 1
  );
  targets-module-null-safe-and-nested-settings = yes (
    coreFeaturesRes.ok
    && b.length coreFeaturesRes.targets.host.box.module.imports == 1
    && (b.head (b.head coreFeaturesRes.targets.host.box.module.imports).imports).port == 9443
  );
  record-type-redacts-secrets-and-catches-bad-fields = yes (
    b.match "sha256:[0-9a-f]{64}" (b.head coreFeaturesRes.inventory.host.box.endpoints).token != null
    && !badRecordRes.ok
    && hasCode badRecordRes "unknown-field"
    && hasCode badRecordRes "missing-field"
  );
  isolate-source-by-ref-only =
    (
      r:
      eq
        [
          r.byRef
          r.byString.ports
          (map (e: e.code) r.byString.errors)
        ]
        [
          {
            ports = [
              1
              2
            ];
          }
          [ 1 ]
          [ "not-a-sink-ref" ]
        ]
    )
      (isolateSourceFleet.ask.isolate { });
  tree-active-query-returns-scope-aspects = yes (
    b.elem "web-tls" coreFeaturesRes.out.activeOnBox && b.elem "tagger" coreFeaturesRes.out.activeOnBox
  );
  block-stops-os-but-allows-custom-root-sink = yes (
    boundaryAndSinkIdentityFleet.ok
    && !(boundaryAndSinkIdentityFleet.out ? os)
    && boundaryAndSinkIdentityFleet.out.customRoot == [ "allowed-custom" ]
    && boundaryAndSinkIdentityFleet.out.passed
  );
  sinkref-disambiguates-ports-across-kinds = eq (boundaryAndSinkIdentityFleet.out.userPorts.alice
    or [ ]
  ) [ 443 ];
  symmetric-boundary-filter-and-isolate-sink = eq boundaryAndSinkIdentityFleet.out.nums.web [
    20
    30
  ];
  emit-wrapped-by-isolate-sink = eq boundaryAndSinkIdentityFleet.out.hostPorts.web [ 8022 ];
  direct-tree-methods-without-echo = yes (
    boundaryAndSinkIdentityFleet.out.directGuests == [ "g1" ]
    && boundaryAndSinkIdentityFleet.out.directProdHosts == [ "web" ]
  );
  into-at-gates-forward-and-sees-parent-and-wrap = yes (
    intoAtFleet.ok
    && b.any (
      m:
      (b.head m.imports) == {
        fromHost = "withGuest";
        region = "eu-central";
        items = [ "nginx" ];
        wrapped = true;
      }
    ) intoAtFleet.out.nixosByHost.withGuest
    && !(b.any (
      m: b.isAttrs (b.head m.imports) && ((b.head m.imports).fromHost or null) == "noGuest"
    ) intoAtFleet.out.nixosByHost.noGuest)
  );
  intoparent-at-sees-parent = yes (
    b.any (
      m:
      (b.head m.imports) == {
        fromGuest = "vm1";
        parentHost = "withGuest";
        vals = [ "gp" ];
      }
    ) intoAtFleet.out.nixosByHost.withGuest
  );
  into-bad-forward-errors = yes (
    !intoAtBadMissingEmit.ok
    && hasCode intoAtBadMissingEmit "bad-sink-forward"
    && !intoAtBadNotSelector.ok
    && hasCode intoAtBadNotSelector "not-selector"
  );
  sink-pkgs-not-shadowing-functor-arg = yes (
    b.attrNames functorModOnWithGuest.__functionArgs == [ "pkgs" ]
    &&
      functorModOnWithGuest { pkgs = "nixpkgs-pkgs"; } == {
        h = "withGuest";
        p = "nixpkgs-pkgs";
        sinkPkgs = [ "sink-pkgs-val" ];
      }
  );
  inherited-sinkref-guest-intercept-and-declaredon = yes (
    inheritedSinkRefFleet.ok
    &&
      b.sort (x: y: x < y) inheritedSinkRefFleet.out.guestFw.gitea == [
        13000
        14000
      ]
    && inheritedSinkRefFleet.out.containers.nas.gitea == { enable = true; }
    && !(inheritedSinkRefFleet.out ? nixosByMachine)
    && inheritedSinkRefFleet.out.homeOk
    && inheritedSinkRefFleet.out.userPorts.alice == [ 2222 ]
  );
}
