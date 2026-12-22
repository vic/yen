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

  # The scope under test. Helper relations keep it next to the current node, so `at.self` stays
  # intact across every branch and negation.
  root = {
    var = "S0";
  };
  varAt = id: { var = "V${toString id}"; };

  # What a node compiles to: body atoms for the current rule, helper rules, external predicates,
  # and the next free id. `unsat` matches nothing.
  nothing = {
    pos = [ ];
    neg = [ ];
    aggs = [ ];
    rules = [ ];
    exts = { };
    unsat = false;
  };
  never =
    id:
    nothing
    // {
      nextId = id;
      unsat = true;
    };

  mergeOut = a: c: {
    pos = a.pos ++ c.pos;
    neg = a.neg ++ c.neg;
    aggs = a.aggs ++ c.aggs;
    rules = a.rules ++ c.rules;
    exts = a.exts // c.exts;
    inherit (c) nextId;
    unsat = a.unsat || c.unsat;
  };

  # The rule `aux S0 cur` for one compiled branch.
  auxRule =
    aux: cur: branch:
    h.optional (!branch.unsat) {
      head = [
        aux
        root
        cur
      ];
      pos = [
        [
          "node"
          root
        ]
        [
          "node"
          cur
        ]
      ]
      ++ branch.pos;
      inherit (branch) neg aggs;
    };

  # Conjunction: every part adds its atoms to the same rule.
  allOf =
    compile: id:
    b.foldl' (acc: part: mergeOut acc (compile acc.nextId part)) (nothing // { nextId = id; });

  # Disjunction: one helper rule per branch.
  anyOf =
    aux: cur: compile: id: parts:
    (
      out:
      nothing
      // {
        inherit (out) rules exts nextId;
        pos = [
          [
            aux
            root
            cur
          ]
        ];
      }
    )
      (
        b.foldl'
          (
            acc: part:
            (branch: {
              rules = acc.rules ++ branch.rules ++ auxRule aux cur branch;
              exts = acc.exts // branch.exts;
              inherit (branch) nextId;
            })
              (compile acc.nextId part)
          )
          {
            rules = [ ];
            exts = { };
            nextId = id;
          }
          parts
      );

  # Negation: no helper row for the current node.
  noneOf =
    aux: cur: branch:
    nothing
    // {
      inherit (branch) exts nextId;
      pos = [
        [
          "node"
          root
        ]
        [
          "node"
          cur
        ]
      ];
      neg = [
        [
          aux
          root
          cur
        ]
      ];
      rules = branch.rules ++ auxRule aux cur branch;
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
      aux: direct:
      (
        hopped:
        nothing
        // {
          inherit (hopped) nextId;
          pos = [
            [
              aux
              root
              cur
            ]
          ];
          rules = direct.rules ++ auxRule aux cur direct ++ hopped.rules ++ auxRule aux cur hopped;
          exts = direct.exts // hopped.exts;
        }
      )
        (
          hop (h.renderKind path) cur direct.nextId (
            target:
            allOf (nextId: k: compileField prefix target [ k ] nextId matcher.${k}) (direct.nextId + 3) (
              h.names matcher
            )
          )
        )
    )
      "${prefix}_nst_${toString id}"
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
      inherit (item) exts nextId;
      pos = [
        [
          "hasChild"
          cur
        ]
      ];
      neg = [
        [
          bad
          root
          cur
        ]
      ];
      rules =
        item.rules
        ++ auxRule ok child item
        ++ [
          {
            head = [
              bad
              root
              cur
            ];
            pos = [
              [
                "node"
                root
              ]
              [
                "parent"
                child
                cur
              ]
            ];
            neg = [
              [
                ok
                root
                child
              ]
            ];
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
