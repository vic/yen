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

  v = name: { var = name; };

  emptyOut = id: {
    pos = [ ];
    neg = [ ];
    aggs = [ ];
    rules = [ ];
    exts = { };
    nextId = id;
    unsat = false;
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

  # Helper predicate taking `(rootVar, curVar)` so `at.self` stays intact across every branch/negation!
  auxHead = name: rootV: curV: [
    name
    rootV
    curV
  ];

  wrapAux =
    auxName: rootV: curV: compiled:
    if compiled.unsat then
      [ ]
    else
      [
        {
          head = auxHead auxName rootV curV;
          pos = [
            [
              "node"
              rootV
            ]
            [
              "node"
              curV
            ]
          ]
          ++ compiled.pos;
          inherit (compiled) neg aggs;
        }
      ];

  # ── Compile `where` matchers into Datalog atoms/rules ──
  compileMatcherAt =
    prefix: id: rootV: curV: fieldPath: matcher:
    (
      fKey:
      if m.isMatcher matcher then
        compileSpecialMatcher prefix id rootV curV fKey matcher
      else if h.isPlainAttrs matcher then
        # Nested attrset OR ref-field traversal (`{ system = { darwin = true; }; }`)!
        # Match either nested field `fKey.sub` OR ref-hop `ref(fKey, curV, K, N), nodeOf(T, K, N)`!
        compileNestedMatcher prefix id rootV curV fieldPath matcher
      else if matcher == null then
        compileSpecialMatcher prefix id rootV curV fKey m.isNull
      else if h.isInstRef matcher then
        (emptyOut id)
        // {
          pos = [
            [
              "ref"
              fKey
              curV
              (h.renderKind matcher.__inst.kind)
              matcher.__inst.name
            ]
          ];
        }
      else
        (emptyOut id)
        // {
          pos = [
            [
              "val"
              fKey
              curV
              matcher
            ]
          ];
        }
    )
      (h.renderKind fieldPath);

  compileSpecialMatcher =
    prefix: id: rootV: curV: fKey: matcher:
    if matcher.__match == "self" then
      (
        kV: nV:
        (emptyOut (id + 2))
        // {
          pos = [
            [
              "ref"
              fKey
              curV
              kV
              nV
            ]
            [
              "nodeOf"
              rootV
              kV
              nV
            ]
          ];
        }
      )
        (v "V${toString id}")
        (v "V${toString (id + 1)}")
    else if matcher.__match == "exists" then
      (
        aux:
        (emptyOut (id + 1))
        // {
          pos = [
            [
              "hasField"
              fKey
              curV
            ]
          ];
        }
      )
        null
    else if matcher.__match == "isNull" then
      (emptyOut id)
      // {
        neg = [
          [
            "hasField"
            fKey
            curV
          ]
        ];
      }
    else if matcher.__match == "nonEmpty" then
      (
        valV:
        (emptyOut (id + 1))
        // {
          pos = [
            [
              "val"
              fKey
              curV
              valV
            ]
            [
              "nonEmpty"
              valV
            ]
          ];
        }
      )
        (v "V${toString id}")
    else if
      b.elem matcher.__match [
        "gt"
        "gte"
        "lt"
        "lte"
        "matches"
      ]
    then
      (
        valV:
        (emptyOut (id + 1))
        // {
          pos = [
            [
              "val"
              fKey
              curV
              valV
            ]
            [
              matcher.__match
              valV
              matcher.val
            ]
          ];
        }
      )
        (v "V${toString id}")
    else if matcher.__match == "contains" then
      if h.isInstRef matcher.val then
        (emptyOut id)
        // {
          pos = [
            [
              "ref"
              fKey
              curV
              (h.renderKind matcher.val.__inst.kind)
              matcher.val.__inst.name
            ]
          ];
        }
      else
        (
          valV:
          (
            auxName:
            (emptyOut (id + 2))
            // {
              pos = [
                [
                  auxName
                  curV
                ]
              ];
              rules = [
                {
                  head = [
                    auxName
                    curV
                  ];
                  pos = [
                    [
                      "val"
                      fKey
                      curV
                      matcher.val
                    ]
                  ];
                  neg = [ ];
                }
                {
                  head = [
                    auxName
                    curV
                  ];
                  pos = [
                    [
                      "val"
                      fKey
                      curV
                      valV
                    ]
                    [
                      "hasInfix"
                      valV
                      matcher.val
                    ]
                  ];
                  neg = [ ];
                }
              ];
            }
          )
            "${prefix}_cnt_${toString (id + 1)}"
        )
          (v "V${toString id}")
    else if matcher.__match == "oneOf" then
      (
        auxName:
        (
          compiledList:
          (emptyOut compiledList.nextId)
          // {
            pos = [ (auxHead auxName rootV curV) ];
            inherit (compiledList) rules;
            inherit (compiledList) exts;
          }
        )
          (
            b.foldl'
              (
                acc: cand:
                (c: {
                  rules = acc.rules ++ c.rules ++ wrapAux auxName rootV curV c;
                  exts = acc.exts // c.exts;
                  inherit (c) nextId;
                })
                  (compileMatcherAt prefix acc.nextId rootV curV [ fKey ] cand)
              )
              {
                rules = [ ];
                exts = { };
                nextId = id + 1;
              }
              matcher.vals
          )
      )
        "${prefix}_one_${toString id}"
    else if matcher.__match == "neq" then
      (
        auxName:
        (
          inner:
          (emptyOut inner.nextId)
          // {
            pos = [
              [
                "node"
                rootV
              ]
              [
                "node"
                curV
              ]
            ];
            neg = [ (auxHead auxName rootV curV) ];
            rules = inner.rules ++ wrapAux auxName rootV curV inner;
            inherit (inner) exts;
          }
        )
          (compileMatcherAt prefix (id + 1) rootV curV [ fKey ] matcher.val)
      )
        "${prefix}_neq_${toString id}"
    else
      (emptyOut id) // { unsat = true; };

  compileNestedDirect =
    prefix: id: rootV: curV: fieldPath: matcher:
    b.foldl' (
      acc: k:
      mergeOut acc (compileMatcherAt prefix acc.nextId rootV curV (fieldPath ++ [ k ]) matcher.${k})
    ) (emptyOut id) (h.names matcher);

  compileNestedRefHop =
    prefix: id: rootV: curV: fieldPath: matcher:
    (
      kV: nV: tV:
      (
        sub:
        sub
        // {
          pos = [
            [
              "ref"
              (h.renderKind fieldPath)
              curV
              kV
              nV
            ]
            [
              "nodeOf"
              tV
              kV
              nV
            ]
          ]
          ++ sub.pos;
        }
      )
        (
          b.foldl' (acc: k: mergeOut acc (compileMatcherAt prefix acc.nextId rootV tV [ k ] matcher.${k})) (
            emptyOut
              (id + 3)
          ) (h.names matcher)
        )
    )
      (v "V${toString id}")
      (v "V${toString (id + 1)}")
      (v "V${toString (id + 2)}");

  compileNestedMatcher =
    prefix: id: rootV: curV: fieldPath: matcher:
    (
      auxName:
      (
        direct:
        (
          hopped:
          (emptyOut hopped.nextId)
          // {
            pos = [ (auxHead auxName rootV curV) ];
            rules =
              direct.rules
              ++ wrapAux auxName rootV curV direct
              ++ hopped.rules
              ++ wrapAux auxName rootV curV hopped;
            exts = direct.exts // hopped.exts;
          }
        )
          (compileNestedRefHop prefix direct.nextId rootV curV fieldPath matcher)
      )
        (compileNestedDirect prefix (id + 1) rootV curV fieldPath matcher)
    )
      "${prefix}_nst_${toString id}";

  # ── Compile Selector AST node into Datalog ──
  compileRuleSelector =
    prefix: id: curV: fn:
    (
      body:
      (
        auxName:
        (
          litAtom:
          (
            joinAtoms:
            (emptyOut (id + 1))
            // {
              pos = [
                [
                  auxName
                  curV
                ]
              ];
              rules = [
                {
                  head = [
                    auxName
                    (body.scope or (v "S"))
                  ];
                  pos = map d.atom ((body.pos or [ ]) ++ (body.when or [ ])) ++ joinAtoms;
                  neg = map d.atom (body.neg or [ ]);
                  aggs = body.aggs or [ ];
                }
              ];
            }
          )
            (
              b.concatMap (l: if b.isAttrs l && l ? join then l.join else [ ]) (
                (body.pos or [ ]) ++ (body.neg or [ ])
              )
            )
        )
          null
      )
        "${prefix}_rul_${toString id}"
    )
      (fn (b.mapAttrs (x: _: d.mkVar x) (b.functionArgs fn)));

  compileAxis =
    prefix: id: rootV: curV: node:
    if node.axis == "parent" then
      (
        pV:
        (
          sub:
          sub
          // {
            pos = [
              [
                "parent"
                curV
                pV
              ]
            ]
            ++ sub.pos;
          }
        )
          (compileNode prefix (id + 1) rootV pV node.item)
      )
        (v "V${toString id}")
    else if node.axis == "under" then
      (
        aV:
        (
          sub:
          sub
          // {
            pos = [
              [
                "ancestor"
                curV
                aV
              ]
            ]
            ++ sub.pos;
          }
        )
          (compileNode prefix (id + 1) rootV aV node.item)
      )
        (v "V${toString id}")
    else if node.axis == "has" then
      (
        dV:
        (
          sub:
          sub
          // {
            pos = [
              [
                "ancestor"
                dV
                curV
              ]
            ]
            ++ sub.pos;
          }
        )
          (compileNode prefix (id + 1) rootV dV node.item)
      )
        (v "V${toString id}")
    else if node.axis == "sibling" then
      (
        pV: sV:
        (
          sub:
          sub
          // {
            pos = [
              [
                "parent"
                curV
                pV
              ]
              [
                "parent"
                sV
                pV
              ]
              [
                "neq"
                curV
                sV
              ]
            ]
            ++ sub.pos;
          }
        )
          (compileNode prefix (id + 2) rootV sV node.item)
      )
        (v "V${toString id}")
        (v "V${toString (id + 1)}")
    else if node.axis == "nearest" then
      if node.of.__sel == "kind" then
        (
          nV:
          (
            sub:
            sub
            // {
              pos = [
                [
                  "nearest"
                  (h.renderKind node.of.kind)
                  curV
                  nV
                ]
              ]
              ++ sub.pos;
            }
          )
            (compileNode prefix (id + 1) rootV nV node.item)
        )
          (v "V${toString id}")
      else
        (emptyOut id) // { unsat = true; }
    else if node.axis == "child" then
      # Universal: has >= 1 child AND no child fails `node.item`!
      (
        okName: badName: cV:
        (
          sub:
          (emptyOut sub.nextId)
          // {
            pos = [
              [
                "hasChild"
                curV
              ]
            ];
            neg = [ (auxHead badName rootV curV) ];
            rules =
              sub.rules
              ++ wrapAux okName rootV cV sub
              ++ [
                {
                  head = auxHead badName rootV curV;
                  pos = [
                    [
                      "node"
                      rootV
                    ]
                    [
                      "parent"
                      cV
                      curV
                    ]
                  ];
                  neg = [ (auxHead okName rootV cV) ];
                }
              ];
            inherit (sub) exts;
          }
        )
          (compileNode prefix (id + 3) rootV cV node.item)
      )
        "${prefix}_cok_${toString id}"
        "${prefix}_cbad_${toString (id + 1)}"
        (v "V${toString (id + 2)}")
    else
      (emptyOut id) // { unsat = true; };

  compileNode =
    prefix: id: rootV: curV: node:
    if node.__sel == "bool" then
      if node.val then
        (emptyOut id)
        // {
          pos = [
            [
              "node"
              curV
            ]
          ];
        }
      else
        (emptyOut id) // { unsat = true; }
    else if node.__sel == "error" then
      (emptyOut id) // { unsat = true; }
    else if node.__sel == "kind" then
      (emptyOut id)
      // {
        pos = [
          [
            "kind"
            (h.renderKind node.kind)
            curV
          ]
        ];
      }
    else if node.__sel == "instance" then
      (emptyOut id)
      // {
        pos = [
          [
            "nodeOf"
            curV
            (h.renderKind node.kind)
            node.name
          ]
        ];
      }
    else if node.__sel == "aspect" then
      (emptyOut id)
      // {
        pos = [
          [
            "has"
            "aspect:${h.renderKind node.path}"
            curV
          ]
        ];
      }
    else if node.__sel == "kitRole" then
      (emptyOut id)
      // {
        pos = [
          [
            "has"
            "krole:${node.kit}:${node.role}"
            curV
          ]
        ];
      }
    else if node.__sel == "assemblyRole" then
      (emptyOut id)
      // {
        pos = [
          [
            "has"
            "arole:${node.assembly}:${node.role}"
            curV
          ]
        ];
      }
    else if node.__sel == "rel" then
      (emptyOut id)
      // {
        pos = [
          [
            node.rel
            curV
          ]
        ];
      }
    else if node.__sel == "rule" then
      compileRuleSelector prefix id curV node.fn
    else if node.__sel == "where" then
      b.foldl' (
        acc: k: mergeOut acc (compileMatcherAt prefix acc.nextId rootV curV [ k ] node.match.${k})
      ) (emptyOut id) (h.names node.match)
    else if node.__sel == "all" then
      b.foldl' (
        acc: it: mergeOut acc (compileNode prefix acc.nextId rootV curV it)
      ) (emptyOut id) node.items
    else if node.__sel == "any" then
      (
        auxName:
        (
          res:
          (emptyOut res.nextId)
          // {
            pos = [ (auxHead auxName rootV curV) ];
            inherit (res) rules exts;
          }
        )
          (
            b.foldl'
              (
                acc: it:
                (c: {
                  rules = acc.rules ++ c.rules ++ wrapAux auxName rootV curV c;
                  exts = acc.exts // c.exts;
                  inherit (c) nextId;
                })
                  (compileNode prefix acc.nextId rootV curV it)
              )
              {
                rules = [ ];
                exts = { };
                nextId = id + 1;
              }
              node.items
          )
      )
        "${prefix}_any_${toString id}"
    else if node.__sel == "not" then
      (
        auxName:
        (
          inner:
          (emptyOut inner.nextId)
          // {
            pos = [
              [
                "node"
                rootV
              ]
              [
                "node"
                curV
              ]
            ];
            neg = [ (auxHead auxName rootV curV) ];
            rules = inner.rules ++ wrapAux auxName rootV curV inner;
            inherit (inner) exts;
          }
        )
          (compileNode prefix (id + 1) rootV curV node.item)
      )
        "${prefix}_not_${toString id}"
    else if node.__sel == "axis" then
      compileAxis prefix id rootV curV node
    else if node.__sel == "via" && h.isFieldRef node.field then
      (
        kV: nV: tV:
        (
          sub:
          sub
          // {
            pos = [
              [
                "ref"
                (h.renderKind node.field.__field.path)
                curV
                kV
                nV
              ]
              [
                "nodeOf"
                tV
                kV
                nV
              ]
            ]
            ++ sub.pos;
          }
        )
          (compileNode prefix (id + 3) rootV tV node.item)
      )
        (v "V${toString id}")
        (v "V${toString (id + 1)}")
        (v "V${toString (id + 2)}")
    else if node.__sel == "targetOf" && h.isFieldRef node.field then
      (
        kV: nV: sV:
        (
          sub:
          sub
          // {
            pos = [
              [
                "nodeOf"
                curV
                kV
                nV
              ]
              [
                "ref"
                (h.renderKind node.field.__field.path)
                sV
                kV
                nV
              ]
            ]
            ++ sub.pos;
          }
        )
          (compileNode prefix (id + 3) rootV sV node.item)
      )
        (v "V${toString id}")
        (v "V${toString (id + 1)}")
        (v "V${toString (id + 2)}")
    else if node.__sel == "pred" then
      (
        extName:
        (emptyOut (id + 1))
        // {
          pos = [
            [
              "scope"
              curV
            ]
            [
              extName
              curV
            ]
          ];
          exts = {
            ${extName} = node.fn;
          };
        }
      )
        "ext:${prefix}_pred_${toString id}"
    else
      (emptyOut id) // { unsat = true; };

  # Compile a top-level `at` selector into rules deriving `headAtom` (e.g. `[ "requested" aKey S ]`)!
  compile =
    prefix: headArgs: sel:
    (
      sV:
      (compiled: {
        rules =
          compiled.rules
          ++ (
            if compiled.unsat then
              [ ]
            else
              [
                {
                  head = headArgs ++ [ sV ];
                  pos = [
                    [
                      "scope"
                      sV
                    ]
                  ]
                  ++ compiled.pos;
                  inherit (compiled) neg aggs;
                }
              ]
          );
        inherit (compiled) exts;
      })
        (compileNode prefix 1 sV sV (s.toAst sel))
    )
      (v "S0");
in
{
  inherit compile;
}
