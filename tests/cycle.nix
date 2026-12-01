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

      # `home` has a `wall = true` with `passUp = [ root.sinks.out ]`: blocks `ports` from leaking to host!
      yen.kinds.home = {
        fields.on = yen.kinds.host;
        wall = true;
        passUp = [ yen.kinds.root.sinks.out ];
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
            tree = [
              { children = yen.kinds.guest; }
              { instances = yen.kinds.host; }
            ];
            bridges = yen.many (map (g: "br-${g.name}") (tree.select { children = yen.kinds.guest; }));
            out.prodVisible = map (h: h.name) (tree.select { instances = yen.kinds.host; });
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

  # Unknown tree request fails with `tree-request`
  badReq = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host = { };
      yen.host.h1 = { };
      yen.aspects.bad = {
        at = yen.kinds.host;
        cycle = _: { tree = [ { bogusRequest = true; } ]; };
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
            tree = [ myActive ];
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
  tree-reads-recorded-in-graph = yes (b.length reactiveFleet.graph.reads == 2);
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
  unknown-tree-request-caught = yes (hasCode badReq "tree-request");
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
}
