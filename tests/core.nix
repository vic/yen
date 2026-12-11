# Core primitive tests: helpers, ref identity, types, secret redaction, reducers, and Kosaraju SCC graphs.
self:
let
  b = builtins;
  inherit (self.tests._shared)
    eq
    yes
    no
    firstCode
    ;
  h = self._core.helpers;
  t = self._core.types;
  r = self._core.reduce;
  g = self._core.graphs;

  kindHost = {
    __kind = [ "host" ];
  };
  kindMachine = {
    __kind = [ "machine" ];
  };
  instWeb = {
    __inst = {
      kind = [ "host" ];
      name = "web";
    };
  };
  instWeb2 = {
    __inst = {
      kind = [ "host" ];
      name = "web";
    };
  };
  instDb = {
    __inst = {
      kind = [ "host" ];
      name = "db";
    };
  };
  fieldDb = {
    __field = {
      kind = [ "app" ];
      path = [ "db" ];
    };
  };

  subtypes = {
    machine = [
      "machine"
      "host"
    ];
    host = [ "host" ];
  };

  mkElem = origin: from: value: {
    inherit origin from value;
    aspect = "test";
  };

  layer1 = mkElem "base" "host:a" {
    rank = 5;
    set = {
      a = 1;
      nested = {
        x = "lo";
        y = "keep";
      };
    };
  };
  layer2 = mkElem "env" "host:a" {
    rank = 20;
    set = {
      a = 2;
      nested.x = "hi";
    };
  };
  layerClash = mkElem "other" "host:a" {
    rank = 20;
    set.a = 9;
  };

  mergedOk = r.merge [
    (mkElem "a" "host:x" { net.port = 80; })
    (mkElem "b" "host:x" { net.tls = true; })
  ];
  mergedConflict = r.merge [
    (mkElem "a" "host:x" { net.port = 80; })
    (mkElem "b" "host:x" { net.port = 443; })
  ];
  fakeDrv = {
    type = "derivation";
    name = "demo";
  };
  mergedDrv = r.merge [
    (mkElem "a" "root" { pkg = fakeDrv; })
    (mkElem "b" "root" { other = 1; })
  ];

  sccGraph = g.fromEdges [
    {
      from = "c";
      to = "b";
    }
    {
      from = "b";
      to = "a";
    }
    {
      from = "a";
      to = "b";
    }
  ];

  recSchema = t.record {
    port = t.opt t.port 8080;
    note = t.maybe t.str;
    sub = t.opt (t.record {
      tls = t.opt t.bool true;
    }) { };
  };
  functorFn = {
    bias = 10;
    __functor =
      selfF:
      {
        a,
        b ? 2,
      }:
      a + b + selfF.bias;
  };
  partialEval = r.evalWith { a = 5; } ({ a, b }: a + b);
in
{
  same-refs = yes (h.same instWeb instWeb2);
  diff-refs = no (h.same instWeb instDb);
  same-kind-vs-inst = no (h.same kindHost instWeb);
  near-typo = eq (b.head (
    h.near "gup" [
      "gpu"
      "cpu"
      "ram"
    ]
  )) "gpu";

  pointing-filters-by-ref =
    eq
      (b.attrNames (
        h.pointing fieldDb {
          api.db = instDb;
          worker.db = [
            instWeb
            instDb
          ];
          orphan.db = instWeb;
        } instDb
      ))
      [
        "api"
        "worker"
      ];

  cascade-priority = eq (h.cascade fieldDb [
    { db = null; }
    { db = instWeb; }
    { db = instDb; }
  ]) instWeb;

  type-subtype-pass = eq (t.checkWith subtypes "f" [ "m" ] kindMachine instWeb) [ ];
  type-list-nested-fail =
    eq
      (b.head (
        t.checkWith subtypes "f" [ "xs" ] (t.listOf t.port) [
          80
          70000
        ]
      )).path
      [
        "xs"
        "1"
      ];
  type-attrs-nested-fail =
    eq
      (b.head (
        t.checkWith subtypes "f" [ "m" ] (t.attrsOf t.int) {
          good = 1;
          bad = "nope";
        }
      )).path
      [
        "m"
        "bad"
      ];

  secret-list-redacted = no (
    b.elem "hunter2" (
      t.redactByType (t.listOf (t.secret t.str)) [
        "hunter2"
        "s3cr3t"
      ]
    )
  );
  secret-maybe-redacted = no (t.redactByType (t.maybe (t.secret t.str)) "hunter2" == "hunter2");
  secret-attrs-redacted = no (
    (t.redactByType (t.attrsOf (t.secret t.str)) { k = "hunter2"; }).k == "hunter2"
  );
  json-safe-handles-fn = eq (t.jsonSafe (x: x)) "<fn>";
  secret-tree-hides-token = no (
    (t.redactTree { creds.token = t.secret t.str; } { creds.token = "raw-pw"; }).creds.token == "raw-pw"
  );

  reduce-one-ok = eq (r.one [ (mkElem "a" "x" 42) ]).value 42;
  reduce-one-err = eq (firstCode
    (r.one [
      (mkElem "a" "x" 1)
      (mkElem "b" "x" 2)
    ]).errors
  ) "one";
  reduce-maybe-empty = eq (r.maybe [ ]).value null;
  reduce-maybe-two-err = eq (firstCode
    (r.maybe [
      (mkElem "a" "x" 1)
      (mkElem "b" "x" 2)
    ]).errors
  ) "maybe";
  reduce-merge-ok = eq mergedOk.value {
    net = {
      port = 80;
      tls = true;
    };
  };
  reduce-merge-conflict = eq (firstCode mergedConflict.errors) "merge-conflict";
  reduce-merge-keeps-drv = eq mergedDrv.value.pkg.name "demo";
  reduce-layers-wins =
    eq
      (r.layers [
        layer1
        layer2
      ]).value
      {
        a = 2;
        nested = {
          x = "hi";
          y = "keep";
        };
      };
  reduce-layers-clash = eq (firstCode
    (r.layers [
      layer1
      layer2
      layerClash
    ]).errors
  ) "layer-conflict";
  reduce-keyed-clash = eq (firstCode
    (r.keyed (x: x.k) [
      (mkElem "a" "x" [
        {
          k = "p";
          v = 1;
        }
      ])
      (mkElem "b" "x" [
        {
          k = "p";
          v = 2;
        }
      ])
    ]).errors
  ) "key-conflict";
  reduce-modules-keyed =
    eq (b.head (r.modules [ (mkElem "aspect:motd" "host:lb" { a = 1; }) ]).value).key
      "aspect:motd#0@host:lb";

  graph-scc-deps-first = eq (g.sccs sccGraph) [
    [
      "a"
      "b"
    ]
    [ "c" ]
  ];
  graph-waves-order =
    eq
      (g.waves (
        g.fromEdges [
          {
            from = "c";
            to = "b";
          }
          {
            from = "b";
            to = "a";
          }
        ]
      ))
      [
        [ "a" ]
        [ "b" ]
        [ "c" ]
      ];
  same-scope-matches-inst-ref = yes (
    h.same
      {
        __scope = {
          id = "host:web";
          kind = [ "host" ];
          name = "web";
        };
      }
      {
        __inst = {
          kind = [ "host" ];
          name = "web";
        };
      }
    && !(h.same
      {
        __scope = {
          id = "host:a/user:vic";
          kind = [ "user" ];
          name = "vic";
        };
      }
      {
        __scope = {
          id = "host:b/user:vic";
          kind = [ "user" ];
          name = "vic";
        };
      }
    )
  );
  engine-hash-present = yes (b.stringLength self._meta.engineHash == 64);

  reduce-deep-merge-and-drv-safe = yes (
    (r.deepMerge [ ]).value == { }
    &&
      (r.deepMerge [
        (mkElem "a" "x" {
          net.ports = [ 80 ];
          net.mode = "http";
          pkg = fakeDrv;
        })
        (mkElem "b" "x" {
          net.ports = [ 443 ];
          net.mode = "https";
          pkg = fakeDrv // {
            name = "demo2";
          };
        })
      ]).value == {
        net = {
          ports = [
            80
            443
          ];
          mode = "https";
        };
        pkg = fakeDrv // {
          name = "demo2";
        };
      }
  );
  reduce-modules-dedup-keys =
    eq
      (map (m: m.key)
        (r.modules [
          (mkElem "a" "x" {
            key = "same";
            imports = [ { v = 1; } ];
          })
          (mkElem "b" "x" {
            key = "same";
            imports = [ { v = 2; } ];
          })
          (mkElem "c" "x" { v = 3; })
        ]).value
      )
      [
        "same"
        "c#0@x"
      ];
  reduce-eval-with-callable-and-partial = yes (
    r.evalWith { x = 1; } 42 == 42
    &&
      r.evalWith {
        a = 3;
        extra = 9;
      } functorFn == 15
    && b.attrNames partialEval.__functionArgs == [ "b" ]
    && partialEval { b = 7; } == 12
  );
  types-record-with-defaults-recursive = eq (t.recordWithDefaults (t.listOf recSchema) [ { } ]) [
    {
      port = 8080;
      note = null;
      sub = {
        tls = true;
      };
    }
  ];
}
