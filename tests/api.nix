# Public API coverage through `yen` only: every `#: yen.<symbol>` of lib/api.nix is exercised here or in a
# docs example (`api-reference` checks `every-symbol-exercised`). Each case checks behavior, not presence.
# Wrong arguments fail with a structured error; nothing is skipped in silence.
self:
let
  b = builtins;
  inherit (self.tests._shared)
    yen
    eq
    yes
    hasCode
    ;

  codesOf = t: v: map (e: e.code) (yen.types.checkWith { } "test" [ ] t v);

  g = yen.graphs.fromEdges [
    {
      from = "a";
      to = "b";
    }
    {
      from = "b";
      to = "c";
    }
  ];

  fleet = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host = {
        fields = {
          cores = yen.types.opt yen.types.int 1;
          owner = yen.types.maybe yen.types.str;
          jumpVia = yen.types.maybe yen.kinds.host;
        };
        spawns.user = _: yen.user;
        sinks.ports = {
          reduce = yen.reduce.list;
          into.out = { host, ports, ... }: { ports.${host.name} = ports; };
        };
      };
      # every element a user sends up through its kind boundary gains 1000
      yen.kinds.user.intercept = [
        (yen.cycle.onBoundary (_: elem: elem // { value = elem.value + 1000; }))
      ];
      yen.host.big = {
        cores = 8;
        owner = "ops";
      };
      yen.host.mid.cores = 4;
      yen.host.small = {
        cores = 2;
        jumpVia = yen.host.mid;
      };
      yen.user.alice = { };

      yen.aspects.at-least-4.at = yen.kinds.host.where { cores = yen.at.gte 4; };
      yen.aspects.under-4.at = yen.kinds.host.where { cores = yen.at.lt 4; };
      yen.aspects.at-most-4.at = yen.at.all [
        (yen.at.kind yen.kinds.host)
        (yen.at.where { cores = yen.at.lte 4; })
      ];
      yen.aspects.no-owner.at = yen.kinds.host.where { owner = yen.at.isNull; };
      yen.aspects.labeled.at = yen.at.pred "eight cores" (s: (s.cores or 0) == 8);
      yen.aspects.emit-port = {
        at = yen.kinds.host.where { cores = yen.at.gte 8; };
        emit = [ (yen.emit yen.kinds.host.sinks.ports 22) ];
      };
      yen.aspects.user-port = {
        at = yen.kinds.user;
        ports = 80;
      };

      yen.relations.reaches = { X, Y }: {
        head = yen.relations.reaches X Y;
        pos = [ (yen.facts.host.jumpVia X Y) ];
      };

      # raw `yen.datalog` with aggregates; its relations are refs declared with no rules
      yen.relations.size = [ ];
      yen.relations.stats = [ ];
      yen.kits.web.roles.server = { };

      yen.queries.api.answer =
        { result }:
        (stats: {
          aggregates = stats.model.holds (yen.relations.stats 7 3 4);
          budget =
            map (e: e.code)
              (yen.datalog.solveProgramWith { budget = 0; }
                [
                  (
                    { X, Y }:
                    {
                      head = yen.relations.size X Y;
                      pos = [ (yen.relations.size Y X) ];
                    }
                  )
                ]
                [ (yen.relations.size 1 2) ]
              ).errors;
          refTypes = map (x: codesOf x.t x.v) [
            {
              t = yen.types.kind;
              v = yen.kinds.host;
            }
            {
              t = yen.types.field;
              v = yen.kinds.host.fields.cores;
            }
            {
              t = yen.types.sink;
              v = yen.kinds.host.sinks.ports;
            }
            {
              t = yen.types.aspect;
              v = yen.aspects.labeled;
            }
            {
              t = yen.types.kit;
              v = yen.kits.web;
            }
            {
              t = yen.types.role;
              v = yen.kits.web.roles.server;
            }
          ];
          stringsForRefs = map (t: codesOf t "host") [
            yen.types.kind
            yen.types.field
            yen.types.sink
            yen.types.aspect
            yen.types.kit
            yen.types.role
          ];
          refKeys = [
            (yen.refKey yen.kinds.host == yen.refKey yen.kinds.host)
            (yen.refKey yen.kinds.host != yen.refKey yen.kinds.user)
            (b.isString (yen.refKey yen.kinds.host))
          ];
          isRef = [
            (yen.isRef yen.kinds.host)
            (yen.isRef yen.host.big)
            (yen.isRef "host")
          ];
          hostKey = yen.refKey yen.kinds.host;
          jsonSafe = yen.types.jsonSafe {
            f = x: x;
            ref = yen.kinds.host;
          };
          # a fleet without invariants still answers check questions
          why = result.check.why (yen.relations.reaches yen.host.small yen.host.mid) != [ ];
          whyNot = result.check.whyNot (yen.relations.reaches yen.host.mid yen.host.small) != [ ];
          deepMerge =
            (yen.reduce.deepMerge [
              {
                from = "a";
                aspect = "a";
                origin = "a";
                value = {
                  xs = [ 1 ];
                  k = 1;
                };
              }
              {
                from = "b";
                aspect = "b";
                origin = "b";
                value = {
                  xs = [ 2 ];
                  k = 2;
                };
              }
            ]).value;
          evalWith = yen.reduce.evalWith { x = 10; } (
            {
              x,
              y ? 5,
            }:
            x + y
          );
          recordWithDefaults = yen.types.recordWithDefaults (yen.types.record {
            port = yen.types.opt yen.types.port 80;
          }) { };
        })
          (
            yen.datalog.solveProgram
              [
                (
                  {
                    T,
                    Lo,
                    Hi,
                    H,
                    N,
                  }:
                  {
                    head = yen.relations.stats T Lo Hi;
                    aggs = [
                      (yen.datalog.sum {
                        out = T;
                        expr = N;
                        pos = [ (yen.relations.size H N) ];
                      })
                      (yen.datalog.min {
                        out = Lo;
                        expr = N;
                        pos = [ (yen.relations.size H N) ];
                      })
                      (yen.datalog.max {
                        out = Hi;
                        expr = N;
                        pos = [ (yen.relations.size H N) ];
                      })
                    ];
                  }
                )
              ]
              [
                (yen.relations.size yen.host.big 3)
                (yen.relations.size yen.host.mid 4)
              ]
          );

      yen.queries.hostInfo = {
        params = {
          host = yen.kinds.host;
          port = yen.types.opt yen.types.port 8080;
        };
        answer =
          {
            host,
            port,
            ...
          }:
          {
            ok = true;
            inherit (host) name;
            isRef = yen.isRef host;
            inherit port;
          };
      };
    }
  );
  q = fleet.ask.api { };
  qCoerced = fleet.ask.hostInfo { host = "big"; };
  qBadInst = fleet.ask.hostInfo { host = "bgi"; };
  qBadParam = fleet.ask.hostInfo {
    host = "big";
    prot = 80;
  };
  activeOn =
    aKey:
    b.sort b.lessThan (b.filter (s: fleet.active.${aKey}.${s}) (b.attrNames fleet.active.${aKey}));

  # Wrong arguments fail: a string for a sink ref, a value for middleware, a kind that hides `yen.sql`.
  badFleet = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host = {
        sinks.ports.reduce = yen.reduce.list;
        wall = true;
        intercept = [
          (yen.cycle.wall [ "ports" ])
          (yen.cycle.redirect "ports" yen.kinds.host.sinks.ports (_: v: v))
          42
        ];
      };
      yen.kinds.sql = { };
      yen.host.h = { };
      yen.aspects.bad-wrap = {
        at = yen.kinds.host;
        wrap = [ (yen.cycle.isolateSink "ports" (_: v: v)) ];
        ports = 1;
      };
      yen.aspects.emit-string = {
        at = yen.kinds.host;
        emit = [ (yen.emit "ports" 1) ];
      };
    }
  );
  badCodes = b.sort b.lessThan (map (e: e.code) badFleet.errors);
in
{
  types-number =
    eq
      [
        (codesOf yen.types.number 1)
        (codesOf yen.types.number 1.5)
        (codesOf yen.types.number "1" != [ ])
      ]
      [
        [ ]
        [ ]
        true
      ];
  types-function-to =
    eq
      [
        (codesOf (yen.types.functionTo yen.types.str) (x: x))
        (codesOf (yen.types.functionTo yen.types.str) 1 != [ ])
      ]
      [
        [ ]
        true
      ];
  types-ref-types-accept-refs = eq q.refTypes [
    [ ]
    [ ]
    [ ]
    [ ]
    [ ]
    [ ]
  ];
  types-ref-types-refuse-strings = yes (b.all (cs: cs != [ ]) q.stringsForRefs);
  types-json-safe = eq q.jsonSafe {
    f = "<fn>";
    ref = q.hostKey;
  };

  at-gte = eq (activeOn "at-least-4") [
    "host:big"
    "host:mid"
  ];
  at-lt = eq (activeOn "under-4") [ "host:small" ];
  at-kind-where-lte = eq (activeOn "at-most-4") [
    "host:mid"
    "host:small"
  ];
  at-is-null = eq (activeOn "no-owner") [
    "host:mid"
    "host:small"
  ];
  at-pred = eq (activeOn "labeled") [ "host:big" ];

  cycle-on-boundary = eq fleet.out.ports.mid [ 1080 ];
  emit-by-ref = eq (b.sort b.lessThan fleet.out.ports.big) [
    22
    1080
  ];
  emit-string-fails = yes (hasCode badFleet "unknown-sink");

  graphs =
    eq
      {
        nodes = b.sort b.lessThan (yen.graphs.nodesOf g);
        reach = b.sort b.lessThan (yen.graphs.reachFrom g "a");
        back = b.sort b.lessThan (yen.graphs.reachFrom (yen.graphs.reverseGraph g) "c");
        topo = yen.graphs.topo g;
        sccs = b.length (yen.graphs.sccs g);
      }
      {
        nodes = [
          "a"
          "b"
          "c"
        ];
        reach = [
          "a"
          "b"
          "c"
        ];
        back = [
          "a"
          "b"
          "c"
        ];
        topo = [
          "a"
          "b"
          "c"
        ];
        sccs = 3;
      };
  graphs-cycle-is-the-loop-only =
    eq
      (yen.graphs.cycles (
        yen.graphs.fromEdges [
          {
            from = "a";
            to = "b";
          }
          {
            from = "b";
            to = "c";
          }
          {
            from = "c";
            to = "b";
          }
        ]
      ))
      [
        [
          "b"
          "c"
          "b"
        ]
      ];

  datalog-sum-min-max = yes q.aggregates;
  datalog-budget = eq q.budget [ "datalog-budget" ];
  ref-key = eq q.refKeys [
    true
    true
    true
  ];
  is-ref = eq q.isRef [
    true
    true
    false
  ];
  near = eq (b.head (
    yen.near "hots" [
      "user"
      "host"
    ]
  )) "host";
  check-questions-without-invariants =
    eq
      [ q.why q.whyNot ]
      [
        true
        true
      ];

  wrong-arguments-fail = yes (
    !badFleet.ok
    && hasCode badFleet "not-a-sink-ref"
    && hasCode badFleet "not-middleware"
    && hasCode badFleet "name-collision"
    && hasCode badFleet "unknown-key"
  );
  wrong-argument-codes = eq (b.filter (c: c == "not-a-sink-ref" || c == "not-middleware") badCodes) [
    "not-a-sink-ref"
    "not-a-sink-ref"
    "not-a-sink-ref"
    "not-middleware"
  ];
  new-api-symbols-work =
    eq
      {
        inherit (q) deepMerge evalWith recordWithDefaults;
      }
      {
        deepMerge = {
          xs = [
            1
            2
          ];
          k = 2;
        };
        evalWith = 15;
        recordWithDefaults = {
          port = 80;
        };
      };
  query-params-coercion-and-validation = yes (
    qCoerced == {
      ok = true;
      name = "big";
      isRef = true;
      port = 8080;
    }
    && !qBadInst.ok
    && b.any (e: e.code == "unknown-instance" && b.elem "big" e.near) qBadInst.errors
    && !qBadParam.ok
    && b.any (e: e.code == "unknown-field" && b.elem "port" e.near) qBadParam.errors
  );
}
