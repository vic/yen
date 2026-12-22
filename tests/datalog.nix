# Tests for Tupu-inspired Datalog engine (semi-naive stratification, aggregates, safety, budget,
# unstratified WFS fallback, certificates, and end-to-end fleet `relations`, `yen.at.rule`, & `invariants`).
self:
let
  b = builtins;
  inherit (self.tests._shared)
    yen
    eq
    yes
    no
    hasCode
    firstCode
    ;
  d = self._core.datalog;

  # 1. Stratified recursive transitive closure (semi-naive fast path!)
  tcRules = [
    {
      head = [
        "reach"
        { var = "X"; }
        { var = "Y"; }
      ];
      pos = [
        [
          "edge"
          { var = "X"; }
          { var = "Y"; }
        ]
      ];
      neg = [ ];
    }
    {
      head = [
        "reach"
        { var = "X"; }
        { var = "Z"; }
      ];
      pos = [
        [
          "reach"
          { var = "X"; }
          { var = "Y"; }
        ]
        [
          "edge"
          { var = "Y"; }
          { var = "Z"; }
        ]
      ];
      neg = [ ];
    }
  ];
  tcFacts = [
    [
      "edge"
      "a"
      "b"
    ]
    [
      "edge"
      "b"
      "c"
    ]
    [
      "edge"
      "c"
      "d"
    ]
  ];
  tcSolved = d.solveProgram { } tcRules tcFacts;

  # 2. Aggregates (`count`, `sum`, `min`, `max`) in higher stratum
  aggRules = [
    {
      head = [
        "clusterStats"
        { var = "C"; }
        { var = "N"; }
        { var = "Tot"; }
      ];
      pos = [
        [
          "cluster"
          { var = "C"; }
        ]
      ];
      neg = [ ];
      aggs = [
        (d.count {
          out = {
            var = "N";
          };
          pos = [
            [
              "mem"
              { var = "C"; }
              { var = "H"; }
              { var = "R"; }
            ]
          ];
        })
        (d.sum {
          out = {
            var = "Tot";
          };
          expr = {
            var = "R";
          };
          pos = [
            [
              "mem"
              { var = "C"; }
              { var = "H"; }
              { var = "R"; }
            ]
          ];
        })
      ];
    }
  ];
  aggFacts = [
    [
      "cluster"
      "prod"
    ]
    [
      "mem"
      "prod"
      "h1"
      16
    ]
    [
      "mem"
      "prod"
      "h2"
      32
    ]
    [
      "mem"
      "prod"
      "h3"
      64
    ]
  ];
  aggSolved = d.solveProgram { } aggRules aggFacts;

  # 3. Static safety (`unsafe-rule`) & aggregate cycle (`agg-cycle`) & budget guard
  unsafeSolved =
    d.solveProgram { }
      [
        {
          head = [
            "bad"
            { var = "Unbound"; }
          ];
          pos = [
            [
              "ok"
              "x"
            ]
          ];
          neg = [ ];
        }
      ]
      [
        [
          "ok"
          "x"
        ]
      ];

  aggCycleSolved =
    d.solveProgram { }
      [
        {
          head = [
            "cnt"
            { var = "N"; }
          ];
          pos = [ ];
          neg = [ ];
          aggs = [
            (d.count {
              out = {
                var = "N";
              };
              pos = [
                [
                  "cnt"
                  { var = "X"; }
                ]
              ];
            })
          ];
        }
      ]
      [ ];

  budgetSolved = d.solveProgramWith { budget = 2; } tcRules tcFacts;

  # 4. Unstratified negation cycle -> exact VRS 3-valued WFS fallback -> `undefined`
  wfsSolved =
    d.solveProgram { }
      [
        {
          head = [ "p" ];
          pos = [ ];
          neg = [ [ "q" ] ];
        }
        {
          head = [ "q" ];
          pos = [ ];
          neg = [ [ "p" ] ];
        }
        {
          head = [ "good" ];
          pos = [ [ "seed" ] ];
          neg = [ ];
        }
      ]
      [ [ "seed" ] ];

  tamperedCert = tcSolved.certificate // {
    true = [
      {
        atom = [
          "reach"
          "a"
          "bogus"
        ];
        stage = 1;
        rule = {
          head = [
            "reach"
            "a"
            "bogus"
          ];
          pos = [ ];
          neg = [ ];
        };
      }
    ];
  };

  # 5. End-to-end Yen fleet: recursive `yen.relations`, `yen.at.rule`, 1-ary relation as `at`, and `yen.invariants`!
  netFleet = yen.eval (
    {
      yen,
      ...
    }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host = {
        fields = {
          peers = yen.types.opt (yen.types.listOf yen.kinds.host) [ ];
          internet = yen.types.opt yen.types.bool false;
          ram = yen.types.opt yen.types.int 8;
        };
        sinks.tags = {
          reduce = yen.reduce.set;
          into.out = { host, tags, ... }: { byHost.${host.name} = tags; };
        };
      };

      yen.host.edge = {
        internet = true;
        peers = [ yen.host.app ];
        ram = 16;
      };
      yen.host.app = {
        peers = [ yen.host.db ];
        ram = 32;
      };
      yen.host.db = {
        ram = 64;
      };
      yen.host.airgap = {
        ram = 8;
      };

      # Recursive transitive reachability relation (ZERO strings — pure Nix refs!)
      yen.relations.reaches = [
        ({ A, B }: {
          head = yen.relations.reaches A B;
          pos = [ (yen.facts.host.peers A B) ];
        })
        (
          {
            A,
            B,
            C,
          }:
          {
            head = yen.relations.reaches A C;
            pos = [
              (yen.relations.reaches A B)
              (yen.facts.host.peers B C)
            ];
          }
        )
      ];

      # 1-ary derived relation used DIRECTLY as `at`!
      yen.relations.exposed = [
        ({ S }: {
          head = yen.relations.exposed S;
          pos = [ (yen.facts.host.internet S true) ];
        })
        ({ E, S }: {
          head = yen.relations.exposed S;
          pos = [
            (yen.facts.host.internet E true)
            (yen.relations.reaches E S)
          ];
        })
      ];

      yen.aspects.hardened = {
        at = yen.relations.exposed;
        tags = "hardened";
      };

      yen.aspects.deep-hop = {
        at = yen.at.rule (
          { E, S }: {
            scope = S;
            pos = [
              (yen.facts.host.internet E true)
              (yen.relations.reaches E S)
            ];
            neg = [ (yen.facts.host.internet S true) ];
          }
        );
        tags = "behind-edge";
      };

      # Invariant: no airgapped host should receive `hardened`
      yen.invariants.airgap-clean = { H }: {
        bad = H;
        pos = [
          (yen.facts.instance H yen.host.airgap)
          (yen.facts.has yen.aspects.hardened H)
        ];
      };
    }
  );

  # Violating fleet fails closed!
  badFleet = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host.fields.port = yen.types.int;
      yen.host.a.port = 80;
      yen.host.b.port = 80;
      yen.invariants.unique-port =
        {
          A,
          B,
          P,
        }:
        {
          bad = [
            A
            B
          ];
          pos = [
            (yen.facts.host.port A P)
            (yen.facts.host.port B P)
            (yen.facts.lt A B)
          ];
        };
    }
  );

  # Clean fleet with negation in invariant (Lean must get a refuted stage for the ground `bad` atom!)
  negInvFleet = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host = { };
      yen.host.web = { };
      yen.aspects.hardened.at = yen.host.web;
      yen.invariants.all-hardened =
        { H }:
        {
          bad = H;
          pos = [ (yen.facts.kind yen.kinds.host H) ];
          neg = [ (yen.facts.has yen.aspects.hardened H) ];
        };
    }
  );

  # Zero-invariant fleet still exports a JSON-safe `check.lean` for shape verification!
  noInvFleet = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host = { };
      yen.host.solo = { };
    }
  );

  # Aggregate invariant marks `"aggregate"` as an external so Lean fails closed rather than dropping it
  aggInvFleet = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host.fields.port = yen.types.int;
      yen.host.a.port = 80;
      yen.invariants.too-few =
        {
          R,
          N,
          H,
        }:
        {
          bad = N;
          pos = [ (yen.facts.kind yen.kinds.root R) ];
          aggs = [
            (yen.facts.count {
              out = N;
              pos = [ (yen.facts.kind yen.kinds.host H) ];
            })
          ];
          when = [ (N.lt 2) ];
        };
    }
  );

  # 6. Inline `aspect.invariant` (across multi-file fragments) + custom `message` on violations!
  inlineInvFleet = yen.eval [
    ({ yen, ... }: {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host.fields.role = yen.types.str;
      yen.host.db = {
        role = "db";
      };
      yen.aspects.ssh = {
        at = yen.kinds.host;
        invariant = { H }: {
          bad = H;
          message = "db hosts must never run ssh";
          pos = [
            (yen.facts.has yen.aspects.ssh H)
            (yen.facts.host.role H "db")
          ];
        };
      };
    })
    ({ yen, ... }: {
      yen.aspects.ssh.invariant = { H }: {
        bad = H;
        message = "second inline rule";
        pos = [
          (yen.facts.has yen.aspects.ssh H)
          (yen.facts.host.role H "nonexistent")
        ];
      };
      yen.invariants.top-msg = { H }: {
        bad = H;
        message = "top-level custom message";
        pos = [ (yen.facts.host.role H "db") ];
      };
    })
  ];

  # Relations with equal definitions share one run. A differing constant or argument order does not.
  X.var = "X";
  Y.var = "Y";
  ruleOf = head: pos: {
    inherit head pos;
  };
  sharedDefs =
    d.solveProgram { }
      [
        (ruleOf
          [ "a1" X ]
          [
            [
              "on"
              "red"
              X
            ]
          ]
        )
        (ruleOf
          [ "a2" X ]
          [
            [
              "on"
              "red"
              X
            ]
          ]
        )
        (ruleOf
          [ "blue" X ]
          [
            [
              "on"
              "blue"
              X
            ]
          ]
        )
        (ruleOf
          [ "b1" X ]
          [
            [
              "a1"
              X
            ]
            [
              "big"
              X
            ]
          ]
        )
        (ruleOf
          [ "b2" X ]
          [
            [
              "a2"
              X
            ]
            [
              "big"
              X
            ]
          ]
        )
        (ruleOf
          [ "p1" X Y ]
          [
            [
              "edge"
              X
              Y
            ]
          ]
        )
        (ruleOf
          [ "p2" Y X ]
          [
            [
              "edge"
              X
              Y
            ]
          ]
        )
        (ruleOf
          [ "p3" X Y ]
          [
            [
              "edge"
              X
              Y
            ]
          ]
        )
        (ruleOf
          [ "src" X ]
          [
            [
              "edge"
              X
              Y
            ]
          ]
        )
        (ruleOf
          [ "dst" Y ]
          [
            [
              "edge"
              X
              Y
            ]
          ]
        )
        (ruleOf
          [ "same" X X ]
          [
            [
              "big"
              X
            ]
          ]
        )
        (ruleOf
          [ "wide" X ]
          [
            [
              "same"
              X
              X
              X
            ]
          ]
        )
      ]
      [
        [
          "on"
          "red"
          "r1"
        ]
        [
          "on"
          "red"
          "r2"
        ]
        [
          "on"
          "blue"
          "b"
        ]
        [
          "big"
          "r2"
        ]
        [
          "edge"
          "u"
          "v"
        ]
      ];
  rowsOf = rel: sharedDefs.db.${rel}.rows;

  # A negation cycle with a comparison: only a position up to 1 may win. `3 -> 2 -> 1 -> 0` and `4 <-> 5`.
  winWith =
    tests:
    (d.solveProgram { }
      [
        {
          head = [
            "win"
            X
          ];
          pos = [
            [
              "move"
              X
              Y
            ]
          ]
          ++ tests.pos or [ ];
          neg = [
            [
              "win"
              Y
            ]
          ]
          ++ tests.neg or [ ];
        }
      ]
      [
        [
          "move"
          3
          2
        ]
        [
          "move"
          2
          1
        ]
        [
          "move"
          1
          0
        ]
        [
          "move"
          4
          5
        ]
        [
          "move"
          5
          4
        ]
      ]
    ).model;
  winnersOf = model: b.filter (a: b.head a == "win") model.true;

  # The same through `yen.relations`: a host wins by moving to one that does not, if its rank is not above 1.
  winFleet = yen.eval (
    { yen, ... }:
    {
      yen.kinds.root.spawns.host = _: yen.host;
      yen.kinds.host.fields = {
        rank = yen.types.int;
        next = yen.types.maybe yen.kinds.host;
      };
      yen.host = {
        h0.rank = 0;
        h1 = {
          rank = 1;
          next = yen.host.h0;
        };
        h2 = {
          rank = 2;
          next = yen.host.h1;
        };
        h3 = {
          rank = 3;
          next = yen.host.h2;
        };
      };
      yen.relations.win =
        {
          X,
          Y,
          R,
          ...
        }:
        {
          head = yen.relations.win X;
          pos = [
            (yen.facts.host.next X Y)
            (yen.facts.host.rank X R)
          ];
          neg = [
            (yen.relations.win Y)
            (yen.facts.gt R 1)
          ];
        };
      yen.aspects.winner.at = yen.relations.win;
    }
  );
in
{
  tc-derived-transitive = yes (
    tcSolved.model.holds [
      "reach"
      "a"
      "d"
    ]
  );
  tc-cert-valid = yes (d.verifyCertificate tcSolved.rules tcSolved.certificate);
  tc-cert-mutant-fails = no (d.verifyCertificate tcSolved.rules tamperedCert);
  tc-proof-exists =
    eq
      (d.proof tcSolved.rules tcSolved.model tcSolved.certificate [
        "reach"
        "a"
        "d"
      ]).atom
      [
        "reach"
        "a"
        "d"
      ];

  agg-count-and-sum = yes (
    aggSolved.model.holds [
      "clusterStats"
      "prod"
      3
      112
    ]
  );
  unsafe-rule-caught = eq (firstCode unsafeSolved.errors) "unsafe-rule";
  agg-cycle-caught = eq (firstCode aggCycleSolved.errors) "agg-cycle";
  budget-guard-caught = eq (firstCode budgetSolved.errors) "datalog-budget";

  wfs-seed-true = yes (wfsSolved.model.holds [ "good" ]);
  wfs-neg-cycle-undefined = eq wfsSolved.model.undefined [
    [ "p" ]
    [ "q" ]
  ];
  wfs-without-test = yes (
    winnersOf (winWith { }) == [
      [
        "win"
        1
      ]
      [
        "win"
        3
      ]
    ]
    && b.length (winWith { }).undefined == 2
  );
  wfs-negated-comparison-decides = yes (
    winnersOf (winWith {
      neg = [
        [
          "gt"
          X
          1
        ]
      ];
    }) == [
      [
        "win"
        1
      ]
    ]
    &&
      (winWith {
        neg = [
          [
            "gt"
            X
            1
          ]
        ];
      }).undefined == [ ]
  );
  wfs-negated-comparison-equals-positive = yes (
    (winWith {
      neg = [
        [
          "gt"
          X
          1
        ]
      ];
    }).true == (winWith {
      pos = [
        [
          "lte"
          X
          1
        ]
      ];
    }).true
  );
  wfs-negated-comparison-in-fleet = eq winFleet.active.winner {
    root = false;
    "host:h0" = false;
    "host:h1" = true;
    "host:h2" = false;
    "host:h3" = false;
  };
  lean-certificate-decides-negated-comparison =
    eq
      (map (e: e.atom) (
        b.filter (e: b.head e.atom == b.toJSON "small")
          (d.leanVerdict { }
            [
              {
                head = [
                  "small"
                  X
                ];
                pos = [
                  [
                    "rank"
                    X
                    Y
                  ]
                ];
                neg = [
                  [
                    "gte"
                    Y
                    2
                  ]
                ];
              }
            ]
            [
              [
                "rank"
                "a"
                3
              ]
              [
                "rank"
                "b"
                1
              ]
            ]
          ).certificate.proved
      ))
      [
        (map b.toJSON [
          "small"
          "b"
        ])
      ];
  wfs-judge-unknown = eq (d.judge wfsSolved.model [ "p" ] [ "good" ]) "refuted";

  # End-to-end Datalog-in-`at` + recursive `yen.relations` + invariants!
  fleet-ok = yes netFleet.ok;
  fleet-rel-at-transitive = eq netFleet.out.byHost {
    edge = [ "hardened" ];
    app = [
      "behind-edge"
      "hardened"
    ];
    db = [
      "behind-edge"
      "hardened"
    ];
  };
  fleet-certified = yes netFleet.check.certified;

  bad-fleet-fails-closed = no badFleet.ok;
  bad-fleet-violation-count = eq (b.length badFleet.check.violations) 1;
  bad-fleet-flake-gated = yes (badFleet.flake ? invalid-flake-errors);
  equal-definitions-same-rows = yes (
    rowsOf "a2" == [
      [
        "a2"
        "r1"
      ]
      [
        "a2"
        "r2"
      ]
    ]
    &&
      rowsOf "b2" == [
        [
          "b2"
          "r2"
        ]
      ]
    &&
      rowsOf "p3" == [
        [
          "p3"
          "u"
          "v"
        ]
      ]
  );
  different-definitions-stay-apart = yes (
    rowsOf "src" == [
      [
        "src"
        "u"
      ]
    ]
    &&
      rowsOf "dst" == [
        [
          "dst"
          "v"
        ]
      ]
    &&
      rowsOf "blue" == [
        [
          "blue"
          "b"
        ]
      ]
    &&
      rowsOf "p2" == [
        [
          "p2"
          "v"
          "u"
        ]
      ]
  );
  equal-definitions-own-proofs =
    eq
      (d.proof sharedDefs.rules sharedDefs.model sharedDefs.certificate [
        "b2"
        "r2"
      ]).rule
      {
        head = [
          "b2"
          "r2"
        ];
        pos = [
          [
            "a2"
            "r2"
          ]
          [
            "big"
            "r2"
          ]
        ];
        neg = [ ];
      };
  equal-definitions-certified = yes (d.verifyCertificate sharedDefs.rules sharedDefs.certificate);
  atom-of-other-width-matches-nothing = eq (rowsOf "wide") [ ];
  flake-exposes-yen-handle = yes (
    netFleet.flake ? yen
    && netFleet.flake.yen.ok
    && !(netFleet.flake.yen ? flake)
    && badFleet.flake ? yen
    && !badFleet.flake.yen.ok
    && b.length badFleet.flake.yen.check.violations == 1
    && !(badFleet.flake ? byHost)
  );

  # Lean 4 certificate export (`result.check.lean`)
  lean-export-present-and-json-safe = yes (
    netFleet.check ? lean
    && b.isString (b.toJSON netFleet.check.lean)
    && b.length netFleet.check.lean.rules == 1
    && b.length netFleet.check.lean.facts > 0
    && b.elem "\"neq\"" netFleet.check.lean.externals
    && b.elem "\"lt\"" netFleet.check.lean.externals
  );
  lean-neg-invariant-refutes-bad = yes (
    negInvFleet.ok
    && negInvFleet.check ? lean
    && b.any (e: b.head e.atom == "\"bad\"") negInvFleet.check.lean.certificate.refuted
    && !b.any (e: b.head e.atom == "\"bad\"") negInvFleet.check.lean.certificate.proved
  );
  lean-bad-fleet-proves-bad = yes (
    badFleet.check ? lean
    && b.any (e: b.head e.atom == "\"bad\"") badFleet.check.lean.certificate.proved
    && !b.any (e: b.head e.atom == "\"bad\"") badFleet.check.lean.certificate.refuted
  );
  lean-zero-invariant-fleet-exports-facts = yes (
    noInvFleet.ok
    && noInvFleet.check ? lean
    && noInvFleet.check.lean.rules == [ ]
    && noInvFleet.check.lean.certificate.proved == [ ]
    && noInvFleet.check.lean.certificate.refuted == [ ]
    && b.any (f: b.head f == "\"scope\"") noInvFleet.check.lean.facts
  );
  lean-agg-invariant-fails-closed-via-external = yes (
    aggInvFleet.check ? lean
    && b.elem "\"aggregate\"" aggInvFleet.check.lean.externals
    && b.any (r: b.any (a: b.head a == "\"aggregate\"") r.pos) aggInvFleet.check.lean.rules
  );
  inline-aspect-invariant-and-custom-message = yes (
    !inlineInvFleet.ok
    && b.length inlineInvFleet.check.violations == 2
    && b.any (
      v: v.invariant == "aspect:ssh#0" && (v.message or null) == "db hosts must never run ssh"
    ) inlineInvFleet.check.violations
    && b.any (
      v: v.invariant == "top-msg" && (v.message or null) == "top-level custom message"
    ) inlineInvFleet.check.violations
    && b.isString (b.toJSON inlineInvFleet.check.lean)
    && b.length inlineInvFleet.check.lean.rules == 3
  );
}
