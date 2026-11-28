# Tupu-inspired Datalog compiler & query planner:
# - Kosaraju SCC stratification (separates stratified fast strata from unstratified negation cycles)
# - Static rule safety check (unbound head / neg / filter variables -> `unsafe-rule`)
# - Aggregate cycle check (`agg-cycle`)
# - Bound-first join ordering with early filter/negation pushdown and composite index column specs
# - Semi-naive delta rule variant generation (`RANGE_DELTA` / `RANGE_FULL` / `RANGE_PREV`)
self:
let
  b = builtins;
  h = self._core.helpers;
  g = self._core.graphs;

  isVar = x: b.isAttrs x && x ? var;

  varsInAtom = a: h.uniq (map (t: t.var) (b.filter isVar (b.tail a)));

  varsInAgg =
    ag:
    h.uniq (
      (if isVar (ag.out or null) then [ ag.out.var ] else [ ])
      ++ (if isVar (ag.expr or null) then [ ag.expr.var ] else [ ])
      ++ b.concatMap varsInAtom (ag.pos or [ ])
      ++ b.concatMap varsInAtom (ag.neg or [ ])
    );

  # External predicate names (comparisons + built-in string/collection matchers)
  extNames = [
    "eq"
    "neq"
    "lt"
    "lte"
    "gt"
    "gte"
    "matches"
    "hasInfix"
    "nonEmpty"
  ];

  isExtName = ext: rel: ext ? ${rel};

  # Dependency graph: headRel depends on bodyRel (with negative/agg markers)
  ruleDeps =
    ext: r:
    (
      hrel:
      map (a: {
        from = hrel;
        to = b.head a;
        neg = false;
        agg = false;
      }) (b.filter (a: !(isExtName ext (b.head a))) (r.pos or [ ]))
      ++ map (a: {
        from = hrel;
        to = b.head a;
        neg = true;
        agg = false;
      }) (b.filter (a: !(isExtName ext (b.head a))) (r.neg or [ ]))
      ++ b.concatMap (
        ag:
        map (a: {
          from = hrel;
          to = b.head a;
          neg = false;
          agg = true;
        }) (b.filter (a: !(isExtName ext (b.head a))) ((ag.pos or [ ]) ++ (ag.neg or [ ])))
      ) (r.aggs or [ ])
    )
      (b.head r.head);

  allRelsIn =
    ext: rules:
    h.uniq (
      b.concatMap (
        r:
        [ (b.head r.head) ]
        ++ map b.head (b.filter (a: !(isExtName ext (b.head a))) ((r.pos or [ ]) ++ (r.neg or [ ])))
        ++ b.concatMap (
          ag: map b.head (b.filter (a: !(isExtName ext (b.head a))) ((ag.pos or [ ]) ++ (ag.neg or [ ])))
        ) (r.aggs or [ ])
      ) rules
    );

  depEdgesFor = ext: rules: b.concatMap (ruleDeps ext) rules;

  buildDepGraph =
    rels: deps:
    h.genAttrs rels (_: [ ])
    // b.mapAttrs (_: ds: h.uniq (map (d: d.to) ds)) (b.groupBy (d: d.from) deps);

  compIndexOf =
    comps:
    b.listToAttrs (
      b.concatLists (
        b.genList (
          i:
          map (rel: {
            name = rel;
            value = i;
          }) (b.elemAt comps i)
        ) (b.length comps)
      )
    );

  classifyComp =
    intraByComp: i: members:
    (inComp: {
      id = i;
      rels = members;
      recursive = b.length members > 1 || b.any (d: d.from == d.to) inComp;
      hasNegCycle = b.any (d: d.neg) inComp;
      hasAggCycle = b.any (d: d.agg) inComp;
    })
      (intraByComp.${toString i} or [ ]);

  # Merge consecutive independent non-recursive strata into wave batches to minimize DB copies!
  waveMergeStep =
    depSetOf: acc: s:
    if
      !s.recursive
      && !s.hasNegCycle
      && !s.hasAggCycle
      && acc.cur != null
      && !(b.any (cid: (depSetOf.${toString s.id} or { }) ? ${cid}) acc.curIds)
    then
      {
        inherit (acc) done;
        cur = acc.cur // {
          rels = acc.cur.rels ++ s.rels;
          compIds = acc.cur.compIds ++ [ s.id ];
        };
        curIds = acc.curIds ++ [ (toString s.id) ];
      }
    else
      (
        flushed:
        if !s.recursive && !s.hasNegCycle && !s.hasAggCycle then
          {
            done = flushed;
            cur = s // {
              compIds = [ s.id ];
            };
            curIds = [ (toString s.id) ];
          }
        else
          {
            done = flushed ++ [
              (s // { compIds = [ s.id ]; })
            ];
            cur = null;
            curIds = [ ];
          }
      )
        (acc.done ++ (if acc.cur == null then [ ] else [ acc.cur ]));

  mergeWaveStrata =
    compOf: deps: rawStrata:
    (
      depSetOf:
      (res: res.done ++ (if res.cur == null then [ ] else [ res.cur ])) (
        b.foldl' (waveMergeStep depSetOf) {
          done = [ ];
          cur = null;
          curIds = [ ];
        } rawStrata
      )
    )
      (
        b.mapAttrs (_: ds: h.keySet (map (d: toString (compOf.${d.to} or (-1))) ds)) (
          b.groupBy (d: toString (compOf.${d.from} or (-1))) deps
        )
      );

  stratifyWith =
    rels: deps: comps:
    (
      compOf:
      (
        intraByComp:
        (rawStrata: {
          inherit compOf;
          strata = mergeWaveStrata compOf deps rawStrata;
        })
          (b.genList (i: classifyComp intraByComp i (b.elemAt comps i)) (b.length comps))
      )
        (
          b.groupBy (d: toString (compOf.${d.from} or (-1))) (
            b.filter (d: (compOf.${d.from} or (-1)) == (compOf.${d.to} or (-1))) deps
          )
        )
    )
      (compIndexOf comps);

  stratify =
    ext: rules:
    (rels: deps: stratifyWith rels deps (g.sccs (buildDepGraph rels deps))) (allRelsIn ext rules) (
      depEdgesFor ext rules
    );

  # ── Bound-first join planner (adapted from tupu/src/plan.c) ──
  argSlot =
    bound: seen: x:
    if !isVar x then
      {
        kind = "const";
        val = x;
      }
    else if bound ? ${x.var} then
      {
        kind = "bound";
        inherit (x) var;
      }
    else if seen ? ${x.var} then
      {
        kind = "eq";
        inherit (x) var;
      }
    else
      {
        kind = "free";
        inherit (x) var;
      };

  buildSlotsStep =
    bound: acc: x:
    (slot: {
      slots = acc.slots ++ [ slot ];
      seen = if slot.kind == "free" then acc.seen // { ${slot.var} = true; } else acc.seen;
      cols = acc.cols ++ (if slot.kind == "const" || slot.kind == "bound" then [ acc.idx ] else [ ]);
      idx = acc.idx + 1;
    })
      (argSlot bound acc.seen x);

  compileAtomStep =
    stepKind: compOf: compId: deltaPos: posIdx: bound: a:
    (built: {
      kind = stepKind;
      rel = b.head a;
      arity = b.length a - 1;
      atom = a;
      inherit (built) slots cols;
      exact = stepKind == "neg" && b.length built.cols == b.length a - 1;
      range =
        if stepKind != "atom" || deltaPos < 0 then
          "full"
        else if posIdx == deltaPos then
          "delta"
        else if (compOf.${b.head a} or (-1)) == compId then
          (if posIdx < deltaPos then "full" else "prev")
        else
          "full";
    })
      (
        b.foldl' (buildSlotsStep bound) {
          slots = [ ];
          seen = { };
          cols = [ ];
          idx = 0;
        } (b.tail a)
      );

  bindAtomVars =
    bound: step:
    b.foldl' (acc: s: if s.kind == "free" then acc // { ${s.var} = true; } else acc) bound step.slots;

  allBound = bound: a: b.all (v: bound ? ${v}) (varsInAtom a);

  canBindEq =
    bound: a:
    b.head a == "eq"
    && b.length a == 3
    && (
      (
        isVar (b.elemAt a 1)
        && !(bound ? ${(b.elemAt a 1).var})
        && (!(isVar (b.elemAt a 2)) || bound ? ${(b.elemAt a 2).var})
      )
      || (
        isVar (b.elemAt a 2)
        && !(bound ? ${(b.elemAt a 2).var})
        && (!(isVar (b.elemAt a 1)) || bound ? ${(b.elemAt a 1).var})
      )
    );

  mkBindEqStep =
    bound: a:
    if isVar (b.elemAt a 1) && !(bound ? ${(b.elemAt a 1).var}) then
      {
        kind = "bind";
        inherit ((b.elemAt a 1)) var;
        src = b.elemAt a 2;
      }
    else
      {
        kind = "bind";
        inherit ((b.elemAt a 2)) var;
        src = b.elemAt a 1;
      };

  # Push all ready filters (ext pos/neg), eq-bindings, and ready negations immediately!
  pushReady =
    ext: compOf: compId: st:
    pushReadyStep ext compOf compId st (b.filter (x: canBindEq st.bound x.atom) st.extPos)
      (b.filter (x: !(canBindEq st.bound x.atom) && allBound st.bound x.atom) st.extPos)
      (b.filter (x: allBound st.bound x.atom) st.extNeg)
      (b.filter (x: allBound st.bound x.atom) st.neg);

  pushReadyStep =
    ext: compOf: compId: st: readyBinds: readyExtPos: readyExtNeg: readyNeg:
    if readyBinds != [ ] then
      (
        firstBind:
        (
          step:
          pushReady ext compOf compId (
            st
            // {
              steps = st.steps ++ [ step ];
              bound = st.bound // {
                ${step.var} = true;
              };
              extPos = b.filter (x: x.i != firstBind.i) st.extPos;
            }
          )
        )
          (mkBindEqStep st.bound firstBind.atom)
      )
        (b.head readyBinds)
    else if readyExtPos != [ ] then
      pushReady ext compOf compId (
        st
        // {
          steps =
            st.steps
            ++ map (x: {
              kind = "extPos";
              inherit (x) atom;
            }) readyExtPos;
          extPos = b.filter (x: !b.any (y: y.i == x.i) readyExtPos) st.extPos;
        }
      )
    else if readyExtNeg != [ ] then
      pushReady ext compOf compId (
        st
        // {
          steps =
            st.steps
            ++ map (x: {
              kind = "extNeg";
              inherit (x) atom;
            }) readyExtNeg;
          extNeg = b.filter (x: !b.any (y: y.i == x.i) readyExtNeg) st.extNeg;
        }
      )
    else if readyNeg != [ ] then
      pushReady ext compOf compId (
        st
        // {
          steps = st.steps ++ map (x: compileAtomStep "neg" compOf compId (-1) (-1) st.bound x.atom) readyNeg;
          neg = b.filter (x: !b.any (y: y.i == x.i) readyNeg) st.neg;
        }
      )
    else
      st;

  scorePos =
    compOf: compId: counts: bound: item:
    (
      boundCnt: nonRec: cnt:
      boundCnt * 1000000 + (if nonRec then 100000 else 0) - (if cnt > 90000 then 90000 else cnt)
    )
      (b.length (b.filter (t: !isVar t || bound ? ${t.var}) (b.tail item.atom)))
      ((compOf.${b.head item.atom} or (-1)) != compId)
      (counts.${b.head item.atom} or 100);

  pickBestPos =
    compOf: compId: counts: deltaPos: bound: posList:
    if deltaPos >= 0 && b.any (x: x.posIdx == deltaPos) posList then
      h.first (x: x.posIdx == deltaPos) posList
    else
      b.foldl' (
        best: cand:
        if
          best == null || scorePos compOf compId counts bound cand > scorePos compOf compId counts bound best
        then
          cand
        else
          best
      ) null posList;

  planLoop =
    ext: compOf: compId: counts: deltaPos: st0:
    (
      st:
      if st.pos == [ ] then
        st
      else
        (
          picked:
          (
            step:
            planLoop ext compOf compId counts (-1) (
              st
              // {
                steps = st.steps ++ [ step ];
                bound = bindAtomVars st.bound step;
                pos = b.filter (x: x.i != picked.i) st.pos;
              }
            )
          )
            (compileAtomStep "atom" compOf compId deltaPos picked.posIdx st.bound picked.atom)
        )
          (pickBestPos compOf compId counts deltaPos st.bound st.pos)
    )
      (pushReady ext compOf compId st0);

  planAggs =
    ext: compOf: compId: counts: st: aggs:
    b.foldl' (
      acc: ag:
      (
        subPlan:
        acc
        // {
          steps = acc.steps ++ [
            {
              kind = "agg";
              inherit (ag) op;
              outVar = ag.out.var;
              targetBound = acc.bound ? ${ag.out.var};
              expr = ag.expr or null;
              sub = subPlan;
            }
          ];
          bound = acc.bound // {
            ${ag.out.var} = true;
          };
          errors = acc.errors ++ subPlan.errors;
        }
      )
        (planBody ext compOf compId counts (-1) acc.bound (ag.pos or [ ]) (ag.neg or [ ]) [ ])
    ) st aggs;

  indexed =
    xs:
    b.genList (i: {
      inherit i;
      atom = b.elemAt xs i;
    }) (b.length xs);

  splitPos =
    ext: posList:
    (posNonExt: {
      pos = b.genList (k: (b.elemAt posNonExt k) // { posIdx = k; }) (b.length posNonExt);
      extPos = b.filter (x: isExtName ext (b.head x.atom)) (indexed posList);
    })
      (b.filter (x: !(isExtName ext (b.head x.atom))) (indexed posList));

  splitNeg = ext: negList: {
    neg = b.filter (x: !(isExtName ext (b.head x.atom))) (indexed negList);
    extNeg = b.filter (x: isExtName ext (b.head x.atom)) (indexed negList);
  };

  unsafeBodyErrs =
    st:
    map (
      x:
      h.errWith "datalog" "unsafe literal `${b.head x.atom}` uses unbound variable(s)" {
        code = "unsafe-rule";
        inherit (x) atom;
        fix = "bind every variable in a positive atom before negating or comparing it";
      }
    ) (st.neg ++ st.extPos ++ st.extNeg);

  planBody =
    ext: compOf: compId: counts: deltaPos: initBound: posList: negList: aggs:
    (
      sp: sn:
      (
        afterPos:
        (
          afterAggs:
          (final: {
            inherit (final) steps bound;
            errors = final.errors ++ unsafeBodyErrs final;
          })
            (pushReady ext compOf compId afterAggs)
        )
          (planAggs ext compOf compId counts afterPos aggs)
      )
        (
          planLoop ext compOf compId counts deltaPos {
            steps = [ ];
            bound = initBound;
            inherit (sp) pos extPos;
            inherit (sn) neg extNeg;
            errors = [ ];
          }
        )
    )
      (splitPos ext posList)
      (splitNeg ext negList);

  headSafetyErrs =
    rule: bound:
    map (
      v:
      h.errWith "datalog"
        "head variable `${v}` in `${b.head rule.head}` is not bound by any positive atom"
        {
          code = "unsafe-rule";
          inherit (rule) head;
          var = v;
          fix = "bind `${v}` in `pos` or an aggregate before using it in the rule head";
        }
    ) (b.filter (v: !(bound ? ${v})) (varsInAtom rule.head));

  planVariant =
    ext: compOf: compId: counts: deltaPos: rule:
    (body: {
      inherit rule deltaPos;
      headRel = b.head rule.head;
      inherit (body) steps;
      errors = body.errors ++ headSafetyErrs rule body.bound;
    })
      (
        planBody ext compOf compId counts deltaPos { } (rule.pos or [ ]) (rule.neg or [ ]) (
          rule.aggs or [ ]
        )
      );

  deltaVariantsFor =
    ext: compOf: compId: counts: rule:
    (
      posNonExt:
      b.concatLists (
        b.genList (
          i:
          if (compOf.${b.head (b.elemAt posNonExt i)} or (-1)) == compId then
            [ (planVariant ext compOf compId counts i rule) ]
          else
            [ ]
        ) (b.length posNonExt)
      )
    )
      (b.filter (a: !(isExtName ext (b.head a))) (rule.pos or [ ]));

  planStratum =
    ext: compOf: counts: rulesByComp: s:
    (
      sRules:
      (naive: delta: {
        inherit (s)
          id
          rels
          recursive
          hasNegCycle
          hasAggCycle
          ;
        rules = sRules;
        inherit naive delta;
        errors =
          (
            if s.hasAggCycle then
              [
                (h.errWith "datalog"
                  "cyclic dependency through aggregate in stratum `${b.concatStringsSep "," s.rels}`"
                  {
                    code = "agg-cycle";
                    inherit (s) rels;
                    fix = "break recursion across `count`/`sum`/`min`/`max` aggregates";
                  }
                )
              ]
            else
              [ ]
          )
          ++ b.concatMap (v: v.errors) naive;
      })
        (map (planVariant ext compOf s.id counts (-1)) sRules)
        (
          if s.recursive && !s.hasNegCycle then
            b.concatMap (deltaVariantsFor ext compOf s.id counts) sRules
          else
            [ ]
        )
    )
      (b.concatMap (cid: rulesByComp.${toString cid} or [ ]) (s.compIds or [ s.id ]));

  planProgram =
    ext: counts: rules:
    (
      st:
      (
        rulesByComp:
        (strata: {
          inherit (st) compOf;
          inherit strata;
          errors = b.concatMap (x: x.errors) strata;
        })
          (map (planStratum ext st.compOf counts rulesByComp) st.strata)
      )
        (b.groupBy (r: toString (st.compOf.${b.head r.head} or (-1))) rules)
    )
      (stratify ext rules);
in
{
  inherit
    isVar
    varsInAtom
    varsInAgg
    extNames
    stratify
    planVariant
    planProgram
    ;
}
