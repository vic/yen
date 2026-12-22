# Compiler from `at` Selector AST directly into Tupu-inspired pure-Nix Datalog rules!
# Every `at` combinator (`kind`, `instance`, `aspect`, `kitRole`, `assemblyRole`, `rel`, `rule`,
# `where`, `all`, `any`, `not`, `parent`, `under`, `nearest`, `child`, `has`, `sibling`, `via`,
# `targetOf`, `self`, `pred`) compiles cleanly into relational Datalog rules with ZERO strings.
self:
let
  b = builtins;
  h = self._core.helpers;
  m = self._core.match;
  s = self._core.select;
  d = self._core.datalog;
  dr = self._core.datalog_ref;

  # The scope under test.
  root = {
    var = "S0";
  };
  varAt = id: { var = "V${toString id}"; };

  # What a node compiles to: body atoms for the current rule, helper rules, external predicates,
  # and the next free id. `unsat` matches nothing. `readsRoot`: an `at.self` below reads the root.
  nothing = {
    pos = [ ];
    neg = [ ];
    aggs = [ ];
    rules = [ ];
    exts = { };
    unsat = false;
    readsRoot = false;
  };
  never =
    id:
    nothing
    // {
      nextId = id;
      unsat = true;
    };

  # A helper relation holds the current node, next to the root only when `at.self` needs it:
  # with another current node the pair would hold every root times every match.
  helperAtom =
    readsRoot: aux: cur:
    if readsRoot || cur == root then
      [
        aux
        root
        cur
      ]
    else
      [
        aux
        cur
      ];
  helperNodes =
    readsRoot: cur:
    h.optional (readsRoot || cur == root) [
      "node"
      root
    ]
    ++ [
      [
        "node"
        cur
      ]
    ];

  # The rule of a helper relation for one compiled branch.
  helperRule =
    readsRoot: aux: cur: branch:
    h.optional (!branch.unsat) {
      head = helperAtom readsRoot aux cur;
      pos = helperNodes readsRoot cur ++ branch.pos;
      inherit (branch) neg aggs;
    };

  # A node that one of the branches of the helper relation `aux` has to match.
  helped =
    aux: cur: branches:
    (
      readsRoot:
      nothing
      // {
        inherit readsRoot;
        inherit (b.elemAt branches (b.length branches - 1)) nextId;
        pos = [ (helperAtom readsRoot aux cur) ];
        rules = b.concatMap (branch: branch.rules ++ helperRule readsRoot aux cur branch) branches;
        exts = b.foldl' (acc: branch: acc // branch.exts) { } branches;
      }
    )
      (b.any (branch: branch.readsRoot) branches);

  # Conjunction: every part adds its atoms to the same rule.
  allOf =
    compile: id: parts:
    if b.length parts == 1 then
      compile id (b.head parts)
    else
      b.foldl' (
        acc: part:
        (out: {
          pos = acc.pos ++ out.pos;
          neg = acc.neg ++ out.neg;
          aggs = acc.aggs ++ out.aggs;
          rules = acc.rules ++ out.rules;
          exts = acc.exts // out.exts;
          inherit (out) nextId;
          unsat = acc.unsat || out.unsat;
          readsRoot = acc.readsRoot || out.readsRoot;
        })
          (compile acc.nextId part)
      ) (nothing // { nextId = id; }) parts;

  # Disjunction: one helper rule per branch.
  anyOf =
    aux: cur: compile: id: parts:
    if parts == [ ] then
      nothing
      // {
        nextId = id;
        pos = [ (helperAtom false aux cur) ];
      }
    else
      helped aux cur (
        b.foldl' (
          acc: part:
          acc ++ [ (compile (if acc == [ ] then id else (b.elemAt acc (b.length acc - 1)).nextId) part) ]
        ) [ ] parts
      );

  # Negation: no helper row for the current node.
  noneOf =
    aux: cur: branch:
    nothing
    // {
      inherit (branch) exts nextId readsRoot;
      pos = helperNodes branch.readsRoot cur;
      neg = [ (helperAtom branch.readsRoot aux cur) ];
      rules = branch.rules ++ helperRule branch.readsRoot aux cur branch;
    };

  # Atoms in front of a compiled part.
  before = atoms: out: out // { pos = atoms ++ out.pos; };

  # ── Compile `where` matchers into Datalog atoms/rules ──
  compileField =
    prefix: cur: path: id: matcher:
    if matcher ? __match then
      compileMatcher prefix cur (h.renderKind path) id matcher
    else if h.isPlainAttrs matcher then
      compileNested prefix cur path id matcher
    else if matcher == null then
      compileMatcher prefix cur (h.renderKind path) id m.isNull
    else
      nothing
      // {
        nextId = id;
        pos = [ (valueAtom (h.renderKind path) cur matcher) ];
      };

  valueAtom =
    fKey: cur: val:
    if h.isInstRef val then
      [
        "ref"
        fKey
        cur
        (h.renderKind val.__inst.kind)
        val.__inst.name
      ]
    else
      [
        "val"
        fKey
        cur
        (d.term val)
      ];

  # A fresh variable for the field value, tested by an external predicate.
  testValue =
    fKey: cur: id: test:
    nothing
    // {
      nextId = id + 1;
      pos = [
        [
          "val"
          fKey
          cur
          (varAt id)
        ]
        test
      ];
    };

  compileMatcher =
    prefix: cur: fKey: id: matcher:
    if matcher.__match == "self" then
      nothing
      // {
        nextId = id + 2;
        readsRoot = true;
        pos = [
          [
            "ref"
            fKey
            cur
            (varAt id)
            (varAt (id + 1))
          ]
          [
            "nodeOf"
            root
            (varAt id)
            (varAt (id + 1))
          ]
        ];
      }
    else if matcher.__match == "exists" then
      nothing
      // {
        nextId = id + 1;
        pos = [
          [
            "hasField"
            fKey
            cur
          ]
        ];
      }
    else if matcher.__match == "isNull" then
      nothing
      // {
        nextId = id;
        neg = [
          [
            "hasField"
            fKey
            cur
          ]
        ];
      }
    else if matcher.__match == "nonEmpty" then
      testValue fKey cur id [
        "nonEmpty"
        (varAt id)
      ]
    else if matcher.__match == "contains" then
      if h.isInstRef matcher.val then
        nothing
        // {
          nextId = id;
          pos = [ (valueAtom fKey cur matcher.val) ];
        }
      else
        containsValue "${prefix}_cnt_${toString (id + 1)}" cur fKey id (d.term matcher.val)
    else if matcher.__match == "oneOf" then
      anyOf "${prefix}_one_${toString id}" cur (compileField prefix cur [ fKey ]) (id + 1) matcher.vals
    else if matcher.__match == "neq" then
      noneOf "${prefix}_neq_${toString id}" cur (compileField prefix cur [ fKey ] (id + 1) matcher.val)
    else if
      b.elem matcher.__match [
        "gt"
        "gte"
        "lt"
        "lte"
        "matches"
      ]
    then
      testValue fKey cur id [
        matcher.__match
        (varAt id)
        (d.term matcher.val)
      ]
    else
      never id;

  # A list holds the item as a value of its own; a string holds it as a substring.
  containsValue =
    aux: cur: fKey: id: val:
    nothing
    // {
      nextId = id + 2;
      pos = [
        [
          aux
          cur
        ]
      ];
      rules =
        map
          (pos: {
            head = [
              aux
              cur
            ];
            inherit pos;
            neg = [ ];
            aggs = [ ];
          })
          [
            [
              [
                "val"
                fKey
                cur
                val
              ]
            ]
            [
              [
                "val"
                fKey
                cur
                (varAt id)
              ]
              [
                "hasInfix"
                (varAt id)
                val
              ]
            ]
          ];
    };

  # Nested attrset OR ref-field traversal (`{ system = { darwin = true; }; }`)!
  # Match either nested field `fKey.sub` OR ref-hop `ref(fKey, curV, K, N), nodeOf(T, K, N)`!
  compileNested =
    prefix: cur: path: id: matcher:
    (
      direct:
      helped "${prefix}_nst_${toString id}" cur [
        direct
        (hop (h.renderKind path) cur direct.nextId (
          target:
          allOf (nextId: k: compileField prefix target [ k ] nextId matcher.${k}) (direct.nextId + 3) (
            h.names matcher
          )
        ))
      ]
    )
      (
        allOf (nextId: k: compileField prefix cur (path ++ [ k ]) nextId matcher.${k}) (id + 1) (
          h.names matcher
        )
      );

  # Follow the ref field `fKey` of `cur` to its target node.
  hop =
    fKey: cur: id: compile:
    before [
      [
        "ref"
        fKey
        cur
        (varAt id)
        (varAt (id + 1))
      ]
      [
        "nodeOf"
        (varAt (id + 2))
        (varAt id)
        (varAt (id + 1))
      ]
    ] (compile (varAt (id + 2)));

  # ── Compile Selector AST node into Datalog ──
  compileRule =
    aux: cur: id: fn:
    (
      compiled:
      nothing
      // {
        nextId = id + 1;
        pos = [
          [
            aux
            cur
          ]
        ];
        # a rule with a string literal derives nothing; `validate` reports its errors
        rules = h.optional (compiled.errors == [ ]) compiled.rule;
      }
    )
      (
        dr.ruleWith null (body: {
          atom = [
            aux
            (body.scope or { var = "S"; })
          ];
        }) "at.rule" fn
      );

  compileAxis =
    prefix: cur: id: node:
    if node.axis == "parent" then
      before [
        [
          "parent"
          cur
          (varAt id)
        ]
      ] (compileNode prefix (varAt id) (id + 1) node.item)
    else if node.axis == "under" then
      before [
        [
          "ancestor"
          cur
          (varAt id)
        ]
      ] (compileNode prefix (varAt id) (id + 1) node.item)
    else if node.axis == "has" then
      before [
        [
          "ancestor"
          (varAt id)
          cur
        ]
      ] (compileNode prefix (varAt id) (id + 1) node.item)
    else if node.axis == "sibling" then
      before [
        [
          "parent"
          cur
          (varAt id)
        ]
        [
          "parent"
          (varAt (id + 1))
          (varAt id)
        ]
        [
          "neq"
          cur
          (varAt (id + 1))
        ]
      ] (compileNode prefix (varAt (id + 1)) (id + 2) node.item)
    else if node.axis == "nearest" && node.of.__sel == "kind" then
      before [
        [
          "nearest"
          (h.renderKind node.of.kind)
          cur
          (varAt id)
        ]
      ] (compileNode prefix (varAt id) (id + 1) node.item)
    else if node.axis == "child" then
      everyChild "${prefix}_cok_${toString id}" "${prefix}_cbad_${toString (id + 1)}" cur (varAt (
        id + 2
      )) (compileNode prefix (varAt (id + 2)) (id + 3) node.item)
    else
      never id;

  # Universal: has >= 1 child AND no child fails the item!
  everyChild =
    ok: bad: cur: child: item:
    nothing
    // {
      inherit (item) exts nextId readsRoot;
      pos = [
        [
          "hasChild"
          cur
        ]
      ];
      neg = [ (helperAtom item.readsRoot bad cur) ];
      rules =
        item.rules
        ++ helperRule item.readsRoot ok child item
        ++ [
          {
            head = helperAtom item.readsRoot bad cur;
            pos =
              h.optional (item.readsRoot || cur == root) [
                "node"
                root
              ]
              ++ [
                [
                  "parent"
                  child
                  cur
                ]
              ];
            neg = [ (helperAtom item.readsRoot ok child) ];
            aggs = [ ];
          }
        ];
    };

  # The one atom of a selector that names a fact or a solved relation, else null.
  atomOf =
    cur: node:
    if node.__sel == "kind" then
      [
        "kind"
        (h.renderKind node.kind)
        cur
      ]
    else if node.__sel == "instance" then
      [
        "nodeOf"
        cur
        (h.renderKind node.kind)
        node.name
      ]
    else if node.__sel == "aspect" then
      [
        "has:aspect:${h.renderKind node.path}"
        cur
      ]
    else if node.__sel == "kitRole" then
      [
        "has:krole:${node.kit}:${node.role}"
        cur
      ]
    else if node.__sel == "assemblyRole" then
      [
        "has:arole:${node.assembly}:${node.role}"
        cur
      ]
    else if node.__sel == "rel" then
      [
        node.rel
        cur
      ]
    else if node.__sel == "bool" && node.val then
      [
        "node"
        cur
      ]
    else
      null;

  compileNode =
    prefix: cur: id: node:
    (
      atom:
      if atom != null then
        nothing
        // {
          nextId = id;
          pos = [ atom ];
        }
      else if node.__sel == "all" then
        allOf (compileNode prefix cur) id node.items
      else if node.__sel == "where" then
        allOf (nextId: k: compileField prefix cur [ k ] nextId node.match.${k}) id (h.names node.match)
      else if node.__sel == "any" then
        anyOf "${prefix}_any_${toString id}" cur (compileNode prefix cur) (id + 1) node.items
      else if node.__sel == "not" then
        noneOf "${prefix}_not_${toString id}" cur (compileNode prefix cur (id + 1) node.item)
      else if node.__sel == "axis" then
        compileAxis prefix cur id node
      else if node.__sel == "rule" then
        compileRule "${prefix}_rul_${toString id}" cur id node.fn
      else if node.__sel == "via" && h.isFieldRef node.field then
        hop (h.renderKind node.field.__field.path) cur id (
          target: compileNode prefix target (id + 3) node.item
        )
      else if node.__sel == "targetOf" && h.isFieldRef node.field then
        before [
          [
            "nodeOf"
            cur
            (varAt id)
            (varAt (id + 1))
          ]
          [
            "ref"
            (h.renderKind node.field.__field.path)
            (varAt (id + 2))
            (varAt id)
            (varAt (id + 1))
          ]
        ] (compileNode prefix (varAt (id + 2)) (id + 3) node.item)
      else if node.__sel == "pred" then
        nothing
        // {
          nextId = id + 1;
          pos = [
            [
              "scope"
              cur
            ]
            [
              "ext:${prefix}_pred_${toString id}"
              cur
            ]
          ];
          exts = {
            "ext:${prefix}_pred_${toString id}" = node.fn;
          };
        }
      else
        never id
    )
      (atomOf cur node);

  # Compile a top-level `at` selector into rules deriving `headAtom` (e.g. `[ "requested" aKey S ]`)!
  compile =
    prefix: headArgs: sel:
    (body: {
      rules =
        body.rules
        ++ h.optional (!body.unsat) {
          head = headArgs ++ [ root ];
          pos = [
            [
              "scope"
              root
            ]
          ]
          ++ body.pos;
          inherit (body) neg aggs;
        };
      inherit (body) exts;
    })
      (compileNode prefix root 1 (s.toAst sel));
in
{
  inherit compile;
}
