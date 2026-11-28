# Tupu-inspired pure-Nix Datalog engine:
# - Stratified fast path with semi-naive delta evaluation (`RANGE_DELTA` / `RANGE_FULL` / `RANGE_PREV`)
# - Bound-first join execution, early filter/neg pushdown, exact O(1) ground negation, composite indexes
# - Aggregates (`count`, `sum`, `min`, `max`), safety checks (`unsafe-rule`, `agg-cycle`), budget guard
# - Single-pass VRS 3-valued WFS fallback ONLY on SCCs with negation cycles (exact `undefined` + certificates)
# - Independent VRS certificate verifier + `why`, `proof`, `whyNot`, `judge`
self:
let
  b = builtins;
  h = self._core.helpers;
  plan = self._core.datalog_plan;

  k = b.toJSON;
  index =
    xs:
    b.listToAttrs (
      map (x: {
        name = k x;
        value = x;
      }) xs
    );
  set = xs: b.mapAttrs (_: _: true) (index xs);

  # ── External predicates & comparisons ──
  isOrdered =
    x: y: (b.isInt x && b.isInt y) || (b.isFloat x && b.isFloat y) || (b.isString x && b.isString y);

  comparisons = {
    eq = ts: b.elemAt ts 0 == b.elemAt ts 1;
    neq = ts: b.elemAt ts 0 != b.elemAt ts 1;
    lt = ts: isOrdered (b.elemAt ts 0) (b.elemAt ts 1) && b.elemAt ts 0 < b.elemAt ts 1;
    lte = ts: isOrdered (b.elemAt ts 0) (b.elemAt ts 1) && b.elemAt ts 0 <= b.elemAt ts 1;
    gt = ts: isOrdered (b.elemAt ts 0) (b.elemAt ts 1) && b.elemAt ts 0 > b.elemAt ts 1;
    gte = ts: isOrdered (b.elemAt ts 0) (b.elemAt ts 1) && b.elemAt ts 0 >= b.elemAt ts 1;
    matches =
      ts:
      b.isString (b.elemAt ts 0)
      && b.isString (b.elemAt ts 1)
      && b.match (b.elemAt ts 1) (b.elemAt ts 0) != null;
    hasInfix =
      ts:
      b.isString (b.elemAt ts 0)
      && b.isString (b.elemAt ts 1)
      && h.hasInfix (b.elemAt ts 1) (b.elemAt ts 0);
    nonEmpty =
      ts:
      (
        v:
        v != null
        && ((b.isList v && v != [ ]) || (h.isPlainAttrs v && v != { }) || (b.isString v && v != ""))
      )
        (b.elemAt ts 0);
  };

  # ── Fluent Datalog variable builder (zero strings: `R.lt 2`, `X.neq Y`, `Name.matches "^prod"`) ──
  mkVar =
    name:
    (
      base:
      base
      // {
        eq = y: [
          "eq"
          base
          y
        ];
        neq = y: [
          "neq"
          base
          y
        ];
        lt = y: [
          "lt"
          base
          y
        ];
        lte = y: [
          "lte"
          base
          y
        ];
        gt = y: [
          "gt"
          base
          y
        ];
        gte = y: [
          "gte"
          base
          y
        ];
        matches = re: [
          "matches"
          base
          re
        ];
        hasInfix = sub: [
          "hasInfix"
          base
          sub
        ];
        nonEmpty = [
          "nonEmpty"
          base
        ];
      }
    )
      { var = name; };

  # ── Canonical term normalization (Yen refs -> JSON-safe ground terms) ──
  term =
    x:
    if plan.isVar x then
      { inherit (x) var; }
    else if b.isList x then
      map term x
    else if h.isScope x then
      x.__scope.id
    else if h.isInstRef x then
      {
        kind = h.renderKind x.__inst.kind;
        name = x.__inst.name;
      }
    else if h.isKindRef x then
      h.renderKind x.__kind
    else if h.isAspectRef x then
      h.renderKind x.__aspect.path
    else if h.isKitRoleRef x then
      "krole:${x.__kitRole.kit}:${x.__kitRole.role}"
    else if h.isAssemblyRoleRef x then
      "arole:${x.__assemblyRole.assembly}:${x.__assemblyRole.role}"
    else if h.isSinkRef x then
      "${h.renderKind x.__sink.kind}:${x.__sink.name}"
    else if h.isFieldRef x then
      "${h.renderKind x.__field.kind}:${h.renderKind x.__field.path}"
    else
      x;

  atom = x: if b.isAttrs x && x ? atom then map term x.atom else map term x;

  normAgg =
    ag:
    ag
    // {
      pos = map atom (ag.pos or [ ]);
      neg = map atom (ag.neg or [ ]);
      expr = if ag ? expr && ag.expr != null then term ag.expr else null;
    };

  ruleNorm = r: {
    head = atom r.head;
    pos = map atom (r.pos or [ ]);
    neg = map atom (r.neg or [ ]);
    aggs = map normAgg (r.aggs or [ ]);
  };

  evalTerm = env: t: if plan.isVar t then env.${t.var} else t;
  subAtom = env: a: [ (b.head a) ] ++ map (evalTerm env) (b.tail a);

  # ── Composite column indexing (adapted from tupu's planned indexes) ──
  colsKey = cols: b.concatStringsSep "," (map toString cols);
  projRow = cols: row: k (map (c: b.elemAt row (c + 1)) cols);

  buildIndex = rows: cols: b.groupBy (projRow cols) rows;

  # Collect all `(rel, cols)` index signatures needed by a list of planned variants
  stepIdxSpecs =
    s:
    if s.kind == "atom" && s.cols != [ ] then
      [ { inherit (s) rel cols; } ]
    else if s.kind == "neg" && !s.exact && s.cols != [ ] then
      [ { inherit (s) rel cols; } ]
    else if s.kind == "agg" then
      b.concatMap stepIdxSpecs s.sub.steps
    else
      [ ];

  planIdxSpecs =
    variants:
    h.uniqBy (x: "${x.rel}@${colsKey x.cols}") (
      b.concatMap (v: b.concatMap stepIdxSpecs v.steps) variants
    );

  mkTable =
    colList: rows:
    (dedup: {
      rows = dedup;
      set = set dedup;
      idx = b.listToAttrs (
        map (cols: {
          name = colsKey cols;
          value = buildIndex dedup cols;
        }) colList
      );
    })
      (b.attrValues (index rows));

  emptyTable = {
    rows = [ ];
    set = { };
    idx = { };
  };

  # ── Step executor over planned variants ──
  matchSlot =
    row: acc: i: slot:
    if acc == null then
      null
    else if slot.kind == "const" then
      if b.elemAt row (i + 1) == slot.val then acc else null
    else if slot.kind == "bound" || slot.kind == "eq" then
      if b.elemAt row (i + 1) == acc.${slot.var} then acc else null
    else
      acc // { ${slot.var} = b.elemAt row (i + 1); };

  matchSlots =
    slots: env: row:
    if b.length row - 1 != b.length slots then
      null
    else
      b.foldl' (acc: i: matchSlot row acc i (b.elemAt slots i)) env (b.genList (i: i) (b.length slots));

  lookupKey =
    env: slots: cols:
    k (map (c: (sl: if sl.kind == "const" then sl.val else env.${sl.var}) (b.elemAt slots c)) cols);

  tableForRange =
    db: prevDb: deltaDb: rel: range:
    if range == "delta" then
      deltaDb.${rel} or emptyTable
    else if range == "prev" then
      prevDb.${rel} or emptyTable
    else
      db.${rel} or emptyTable;

  candidatesForStep =
    tab: env: step:
    if step.cols == [ ] then
      tab.rows
    else
      tab.idx.${colsKey step.cols}.${lookupKey env step.slots step.cols} or [ ];

  evalAggValue =
    op: expr: envs:
    if op == "count" then
      {
        ok = true;
        val = b.length envs;
      }
    else if op == "sum" then
      {
        ok = true;
        val = b.foldl' (acc: e: acc + evalTerm e expr) 0 envs;
      }
    else if envs == [ ] then
      {
        ok = false;
        val = null;
      }
    else if op == "min" then
      {
        ok = true;
        val = b.foldl' (m: e: (v: if m == null || v < m then v else m) (evalTerm e expr)) null envs;
      }
    else if op == "max" then
      {
        ok = true;
        val = b.foldl' (m: e: (v: if m == null || v > m then v else m) (evalTerm e expr)) null envs;
      }
    else
      {
        ok = false;
        val = null;
      };

  execAggStep =
    ext: db: prevDb: deltaDb: step: env:
    (
      agg:
      if !agg.ok then
        [ ]
      else if step.targetBound then
        h.optional (env.${step.outVar} == agg.val) env
      else
        [ (env // { ${step.outVar} = agg.val; }) ]
    )
      (evalAggValue step.op step.expr (execSteps ext db prevDb deltaDb step.sub.steps [ env ]));

  execOneStep =
    ext: db: prevDb: deltaDb: envs: step:
    if envs == [ ] then
      [ ]
    else if step.kind == "atom" then
      (
        tab:
        b.concatMap (
          env: b.filter (x: x != null) (map (matchSlots step.slots env) (candidatesForStep tab env step))
        ) envs
      )
        (tableForRange db prevDb deltaDb step.rel step.range)
    else if step.kind == "neg" then
      (
        tab:
        if step.exact then
          b.filter (env: !(tab.set ? ${k (subAtom env step.atom)})) envs
        else
          b.filter (
            env: !b.any (r: matchSlots step.slots env r != null) (candidatesForStep tab env step)
          ) envs
      )
        (db.${step.rel} or emptyTable)
    else if step.kind == "bind" then
      map (env: env // { ${step.var} = evalTerm env step.src; }) envs
    else if step.kind == "extPos" then
      b.filter (env: ext.${b.head step.atom} (b.tail (subAtom env step.atom)) == true) envs
    else if step.kind == "extNeg" then
      b.filter (env: ext.${b.head step.atom} (b.tail (subAtom env step.atom)) != true) envs
    else if step.kind == "agg" then
      b.concatMap (execAggStep ext db prevDb deltaDb step) envs
    else
      envs;

  execSteps =
    ext: db: prevDb: deltaDb: steps: initEnvs:
    b.foldl' (execOneStep ext db prevDb deltaDb) initEnvs steps;

  # Execute one planned variant -> list of `{ atom; rule; }` derivations
  runVariant =
    ext: db: prevDb: deltaDb: v:
    map (env: {
      atom = subAtom env v.rule.head;
      rule = {
        head = subAtom env v.rule.head;
        pos = map (subAtom env) (b.filter (a: !(ext ? ${b.head a})) v.rule.pos);
        neg = map (subAtom env) (b.filter (a: !(ext ? ${b.head a})) v.rule.neg);
      };
    }) (execSteps ext db prevDb deltaDb v.steps [ { } ]);

  # Collect genuinely new rows per head relation in a stratum round (O(N) via C++ listToAttrs + groupBy!)
  collectNew =
    db: derivs:
    (
      fresh:
      (deduped: {
        byRel = b.mapAttrs (_: map (d: d.atom)) (b.groupBy (d: b.head d.atom) deduped);
        prov = deduped;
        count = b.length deduped;
      })
        (
          b.attrValues (
            b.listToAttrs (
              map (d: {
                name = k d.atom;
                value = d;
              }) fresh
            )
          )
        )
    )
      (b.filter (d: !((db.${b.head d.atom} or emptyTable).set ? ${k d.atom})) derivs);

  colsByRel = specs: b.mapAttrs (_: xs: map (x: x.cols) xs) (b.groupBy (x: x.rel) specs);

  mergeDbRows =
    colMap: db: newByRel:
    db
    // b.mapAttrs (
      rel: rows: mkTable (colMap.${rel} or [ ]) ((db.${rel}.rows or [ ]) ++ rows)
    ) newByRel;

  mkDeltaDb = colMap: newByRel: b.mapAttrs (rel: rows: mkTable (colMap.${rel} or [ ]) rows) newByRel;

  # Semi-naive fixpoint loop for a stratified recursive SCC
  semiNaiveLoop =
    ext: budget: colMap: variants: st:
    if st.budgetHit || st.deltaCount == 0 then
      st
    else
      (
        fresh:
        if st.derived + fresh.count > budget then
          st // { budgetHit = true; }
        else
          semiNaiveLoop ext budget colMap variants {
            prevDb = st.db;
            db = mergeDbRows colMap st.db fresh.byRel;
            deltaDb = mkDeltaDb colMap fresh.byRel;
            deltaCount = fresh.count;
            derived = st.derived + fresh.count;
            stage = st.stage + 1;
            prov = st.prov ++ map (d: d // { inherit (st) stage; }) fresh.prov;
            inherit (st) undefined wfsCerts;
            budgetHit = false;
          }
      )
        (collectNew st.db (b.concatMap (runVariant ext st.db st.prevDb st.deltaDb) variants));

  runStratifiedWith =
    ext: budget: colMap: stratum: st: fresh0: db1:
    if !stratum.recursive || fresh0.count == 0 then
      {
        prevDb = st.db;
        db = db1;
        deltaDb = { };
        deltaCount = 0;
        derived = st.derived + fresh0.count;
        stage = st.stage + 1;
        prov = st.prov ++ map (d: d // { inherit (st) stage; }) fresh0.prov;
        inherit (st) undefined wfsCerts;
        budgetHit = false;
      }
    else
      semiNaiveLoop ext budget colMap stratum.delta {
        prevDb = st.db;
        db = db1;
        deltaDb = mkDeltaDb colMap fresh0.byRel;
        deltaCount = fresh0.count;
        derived = st.derived + fresh0.count;
        stage = st.stage + 1;
        prov = st.prov ++ map (d: d // { inherit (st) stage; }) fresh0.prov;
        inherit (st) undefined wfsCerts;
        budgetHit = false;
      };

  runStratified =
    ext: budget: colMap: stratum: st:
    (
      fresh0:
      if st.derived + fresh0.count > budget then
        st // { budgetHit = true; }
      else if fresh0.count == 0 then
        st
      else
        runStratifiedWith ext budget colMap stratum st fresh0 (mergeDbRows colMap st.db fresh0.byRel)
    )
      (collectNew st.db (b.concatMap (runVariant ext st.db st.db st.db) stratum.naive));

  # ── Single-pass VRS 3-valued WFS solver (used ONLY on unstratified SCCs with negation cycles!) ──
  atomsOf =
    rules: b.attrValues (index (b.concatMap (r: [ r.head ] ++ r.pos or [ ] ++ r.neg or [ ]) rules));

  keyed = map (r: {
    head = k r.head;
    pos = map k (r.pos or [ ]);
    neg = map k (r.neg or [ ]);
  });

  lmStep =
    kr: t:
    b.foldl' (
      t2: r: if t2 ? ${r.head} || !b.all (p: t2 ? ${p}) r.pos then t2 else t2 // { ${r.head} = true; }
    ) t kr;

  lmNext =
    kr: t: t2:
    if b.length (b.attrNames t2) == b.length (b.attrNames t) then t else lmFrom kr t2;
  lmFrom = kr: t: lmNext kr t (lmStep kr t);
  lm = kr: lmFrom kr { };

  firesIn = st: r: b.all (p: st.t ? ${p}) r.pos && b.all (n: st.f ? ${n}) r.neg;

  mayIn =
    kr: st:
    lm (
      map (r: r // { neg = [ ]; }) (
        b.filter (r: !b.any (p: st.f ? ${p}) r.pos && !b.any (n: st.t ? ${n}) r.neg) kr
      )
    );

  stageAt =
    n: xs:
    b.listToAttrs (
      map (x: {
        name = x;
        value = n;
      }) xs
    );

  roundWith = st: tp: gus: {
    t = st.t // stageAt st.k tp;
    f = st.f // stageAt st.k gus;
    k = st.k + 1;
    done = tp == [ ] && gus == [ ];
  };

  unfoundedAt =
    keys: st: may:
    b.filter (x: !(may ? ${x}) && !(st.f ? ${x})) keys;

  round =
    kr: keys: st:
    roundWith st (b.filter (x: !(st.t ? ${x})) (map (r: r.head) (b.filter (firesIn st) kr))) (
      unfoundedAt keys st (mayIn kr st)
    );

  stagesNext =
    kr: keys: st: n:
    if n.done then st else stagesFrom kr keys n;
  stagesFrom =
    kr: keys: st:
    stagesNext kr keys st (round kr keys st);

  decidedBefore =
    final: s: r:
    b.all (p: (final.t.${p} or s) < s) r.pos && b.all (n: (final.f.${n} or s) < s) r.neg;

  ruleAt =
    kr: final: s: is:
    b.head (b.filter (i: decidedBefore final s (b.elemAt kr i)) is);

  buildCert = rules: kr: byKey: final: byHead: {
    true = map (x: {
      atom = byKey.${x};
      stage = final.t.${x};
      rule = b.elemAt rules (ruleAt kr final final.t.${x} byHead.${x});
    }) (b.attrNames final.t);
    false = map (x: {
      atom = byKey.${x};
      stage = final.f.${x};
    }) (b.attrNames final.f);
  };

  buildModel = atoms: final: {
    true = b.filter (a: final.t ? ${k a}) atoms;
    false = b.filter (a: final.f ? ${k a}) atoms;
    undefined = b.filter (a: !(final.t ? ${k a}) && !(final.f ? ${k a})) atoms;
    holds = a: final.t ? ${k (atom a)};
  };

  solvePrepared =
    rules: kr: byKey:
    (final: {
      model = buildModel (b.attrValues byKey) final;
      certificate = buildCert rules kr byKey final (
        b.groupBy (i: (b.elemAt kr i).head) (b.genList (i: i) (b.length kr))
      );
    })
      (
        stagesFrom kr (b.attrNames byKey) {
          t = { };
          f = { };
          k = 0;
        }
      );

  solveRules = rules: solvePrepared rules (keyed rules) (index (atomsOf rules));

  # Ground an unstratified SCC using positive closure over already-settled `db`,
  # keeping every original rule's `neg` atoms intact for exact VRS 3-valued WFS!
  stripNegFromRule = r: r // { neg = [ ]; };

  posClosureStep =
    ext: colMap: posVariants: db:
    (
      fresh:
      if fresh.count == 0 then
        db
      else
        posClosureStep ext colMap posVariants (mergeDbRows colMap db fresh.byRel)
    )
      (collectNew db (b.concatMap (runVariant ext db db db) posVariants));

  groundWithOriginalNeg =
    ext: upperDb: origRule: posVariant:
    map (env: {
      head = subAtom env origRule.head;
      pos = map (subAtom env) (b.filter (a: !(ext ? ${b.head a})) (origRule.pos or [ ]));
      neg = map (subAtom env) (b.filter (a: !(ext ? ${b.head a})) (origRule.neg or [ ]));
    }) (execSteps ext upperDb upperDb upperDb posVariant.steps [ { } ]);

  runUnstratified =
    ext: _budget: colMap: stratum: st:
    (
      posVariants:
      (
        upperDb:
        (
          groundRules:
          (
            factRules:
            (
              solved:
              (
                sccSet:
                (
                  newTrue:
                  st
                  // {
                    db = mergeDbRows colMap st.db (b.groupBy b.head newTrue);
                    undefined = st.undefined ++ b.filter (a: sccSet ? ${b.head a}) solved.model.undefined;
                    stage = st.stage + 1;
                    prov =
                      st.prov
                      ++ map (e: {
                        inherit (e) atom rule;
                        stage = st.stage + e.stage;
                      }) (b.filter (e: sccSet ? ${b.head e.atom}) solved.certificate.true);
                    wfsCerts = st.wfsCerts ++ [
                      {
                        rules = factRules ++ groundRules;
                        inherit (solved) certificate;
                      }
                    ];
                  }
                )
                  (b.filter (a: sccSet ? ${b.head a}) solved.model.true)
              )
                (h.keySet stratum.rels)
            )
              (solveRules (factRules ++ groundRules))
          )
            (
              map (f: {
                head = f;
                pos = [ ];
                neg = [ ];
              }) (b.concatLists (h.mapAttrsToList (_: tab: tab.rows) st.db))
            )
        )
          (b.concatLists (h.zipWith (groundWithOriginalNeg ext upperDb) stratum.rules posVariants))
      )
        (posClosureStep ext colMap posVariants st.db)
    )
      (map (r: plan.planVariant ext { } (-1) { } (-1) (stripNegFromRule r)) stratum.rules);

  # ── Top-level Tupu-inspired solver ──
  initDb =
    colMap: facts:
    b.mapAttrs (rel: rows: mkTable (colMap.${rel} or [ ]) rows) (b.groupBy b.head (map atom facts));

  countsOfFacts = facts: b.mapAttrs (_: b.length) (b.groupBy b.head (map atom facts));

  execAllStrata =
    ext: budget: colMap: planned: initSt:
    b.foldl' (
      st: stratum:
      if st.budgetHit then
        st
      else if stratum.rules == [ ] then
        st
      else if stratum.hasNegCycle then
        runUnstratified ext budget colMap stratum st
      else
        runStratified ext budget colMap stratum st
    ) initSt planned.strata;

  allFactsFromDb = db: b.attrValues (index (b.concatLists (h.mapAttrsToList (_: tab: tab.rows) db)));

  buildResult =
    ext: budget: facts: normRules: planned: final:
    (
      trueAtoms:
      (
        trueSet:
        (
          undefSet:
          (allCertRules: {
            inherit (final) db prov wfsCerts;
            errors =
              planned.errors
              ++ h.optional final.budgetHit (
                h.errWith "datalog" "Datalog derivation exceeded budget (${toString budget} rows)" {
                  code = "datalog-budget";
                  inherit budget;
                  fix = "check for runaway recursion or raise the budget";
                }
              );
            model = {
              true = trueAtoms;
              undefined = h.uniqBy k final.undefined;
              false = [ ];
              holds = a: (aN: (final.db.${b.head aN}.set or { }) ? ${k aN}) (atom a);
              isUndefined = a: undefSet ? ${k (atom a)};
            };
            certificate = {
              true =
                map (f: {
                  atom = atom f;
                  stage = 0;
                  rule = {
                    head = atom f;
                    pos = [ ];
                    neg = [ ];
                  };
                }) facts
                ++ final.prov;
              false =
                map
                  (a: {
                    atom = a;
                    stage = 0;
                  })
                  (
                    h.uniqBy k (
                      b.filter (a: !(trueSet ? ${k a}) && !(undefSet ? ${k a})) (
                        b.concatMap (p: p.rule.neg or [ ]) final.prov
                      )
                    )
                  );
            };
            rules = allCertRules;
          })
            (
              map (f: {
                head = atom f;
                pos = [ ];
                neg = [ ];
              }) facts
              ++ map (p: p.rule) final.prov
            )
        )
          (set final.undefined)
      )
        (set trueAtoms)
    )
      (allFactsFromDb final.db);

  solveProgramWith =
    {
      ext ? { },
      budget ? 100000,
    }:
    rules: facts:
    (
      allExt: normRules:
      (
        planned:
        (
          colMap:
          if planned.errors != [ ] then
            {
              db = initDb { } facts;
              prov = [ ];
              wfsCerts = [ ];
              inherit (planned) errors;
              model = {
                true = map atom facts;
                undefined = [ ];
                false = [ ];
                holds = _: false;
                isUndefined = _: false;
              };
              certificate = {
                true = [ ];
                false = [ ];
              };
              rules = [ ];
            }
          else
            buildResult allExt budget facts normRules planned (
              execAllStrata allExt budget colMap planned {
                db = initDb colMap facts;
                prevDb = { };
                deltaDb = { };
                deltaCount = 0;
                derived = 0;
                stage = 1;
                prov = [ ];
                undefined = [ ];
                wfsCerts = [ ];
                budgetHit = false;
              }
            )
        )
          (colsByRel (planIdxSpecs (b.concatMap (s: s.naive ++ s.delta) planned.strata)))
      )
        (plan.planProgram allExt (countsOfFacts facts) normRules)
    )
      (comparisons // ext)
      (map ruleNorm rules);

  solveProgram =
    ext: rules: facts:
    solveProgramWith { inherit ext; } rules facts;

  # ── Independent VRS Certificate Verifier ──
  normCertRule = r: {
    inherit (r) head;
    pos = r.pos or [ ];
    neg = r.neg or [ ];
  };
  stagesOf =
    es:
    b.listToAttrs (
      map (e: {
        name = k e.atom;
        value = e.stage;
      }) es
    );
  before =
    m: s: x:
    m ? ${k x} && m.${k x} < s;
  notAfter =
    m: s: x:
    m ? ${k x} && m.${k x} <= s;
  supportedIn =
    program: T: U: e:
    program ? ${k (normCertRule e.rule)}
    && k e.rule.head == k e.atom
    && b.all (before T e.stage) (e.rule.pos or [ ])
    && b.all (before U e.stage) (e.rule.neg or [ ]);
  unfoundedIn =
    byHead: T: U: e:
    b.all (r: b.any (notAfter U e.stage) r.pos || b.any (before T e.stage) r.neg) (
      byHead.${k e.atom} or [ ]
    );
  verifyWith =
    cert: program: byHead: T: U:
    b.all (supportedIn program T U) cert.true && b.all (unfoundedIn byHead T U) cert.false;

  verifyCertificate =
    rules: cert:
    verifyWith cert (set (map normCertRule rules)) (b.groupBy (r: k r.head) (
      map normCertRule rules
    )) (stagesOf cert.true) (stagesOf cert.false);

  # ── Explanations (`why`, `proof`, `whyNot`, `judge`) ──
  why =
    rules: model: target:
    (
      t: a:
      b.filter (
        r: r.head == a && b.all (p: t ? ${k p}) (r.pos or [ ]) && !b.any (n: t ? ${k n}) (r.neg or [ ])
      ) rules
    )
      (set model.true)
      (atom target);

  ruleOfAtom =
    cert:
    b.listToAttrs (
      map (e: {
        name = k e.atom;
        value = e.rule;
      }) cert.true
    );

  proofIn =
    byRule: u: a:
    if byRule ? ${k a} then
      {
        atom = a;
        rule = byRule.${k a};
        pos = map (proofIn byRule u) (byRule.${k a}.pos or [ ]);
        neg = byRule.${k a}.neg or [ ];
      }
    else
      {
        atom = a;
        status = if u ? ${k a} then "undefined" else "false";
      };

  proof =
    _rules: model: cert: target:
    proofIn (ruleOfAtom cert) (set model.undefined) (atom target);

  whyNotFrom =
    t: u: rs: a:
    if t ? ${k a} then
      [ ]
    else if rs == [ ] then
      [
        {
          rule = null;
          reason = "no rule has this head";
        }
      ]
    else
      map (r: {
        rule = r;
        missing = b.filter (p: !(t ? ${k p})) (r.pos or [ ]);
        blocking = b.filter (n: t ? ${k n}) (r.neg or [ ]);
        undefinedBody = b.filter (x: u ? ${k x}) ((r.pos or [ ]) ++ (r.neg or [ ]));
      }) rs;

  whyNot =
    rules: model: target:
    whyNotFrom (set model.true) (set model.undefined) (b.filter (r: r.head == atom target) rules) (
      atom target
    );

  verdictOf =
    p: n: uEither:
    if p && n then
      "both"
    else if p then
      "supported"
    else if n then
      "refuted"
    else if uEither then
      "unknown"
    else
      "neither";

  judge =
    w: atomPos: atomNeg:
    verdictOf (w.holds atomPos) (w.holds atomNeg) (
      b.elem (atom atomPos) w.undefined || b.elem (atom atomNeg) w.undefined
    );

  # ── Ergonomic Nix Datalog aggregate builders (zero strings!) ──
  mkAgg =
    op:
    {
      out,
      expr ? null,
      pos ? [ ],
      neg ? [ ],
    }:
    {
      inherit
        op
        out
        expr
        pos
        neg
        ;
    };

  count = spec: mkAgg "count" spec;
  sum = spec: mkAgg "sum" spec;
  min = spec: mkAgg "min" spec;
  max = spec: mkAgg "max" spec;

  # ── Lean 4 independent verifier payload (`result.check.lean`) ──
  keyTerm = t: if plan.isVar t then { inherit (t) var; } else k t;
  keyAtom = map keyTerm;
  keyRule = r: {
    head = keyAtom r.head;
    pos = map keyAtom (r.pos or [ ]);
    neg = map keyAtom (r.neg or [ ]);
  };

  groundRuleForCert =
    ext: upperDb: origRule: posVariant:
    map
      (env: {
        head = subAtom env origRule.head;
        pos = map (subAtom env) (b.filter (a: !(ext ? ${b.head a})) (origRule.pos or [ ]));
        neg = map (subAtom env) (b.filter (a: !(ext ? ${b.head a})) (origRule.neg or [ ]));
      })
      (
        b.filter (
          env:
          !b.any (a: ext.${b.head a} (b.tail (subAtom env a))) (
            b.filter (a: ext ? ${b.head a}) (origRule.neg or [ ])
          )
        ) (execSteps ext upperDb upperDb upperDb posVariant.steps [ { } ])
      );

  exportRuleForLean =
    r:
    if (r.aggs or [ ]) != [ ] then
      r
      // {
        pos = (r.pos or [ ]) ++ [ [ "aggregate" ] ];
        aggs = [ ];
      }
    else
      r;

  leanCertFor =
    allExt: normRules: normFacts: hasAggs:
    if
      normRules == [ ]
      || hasAggs
      || (plan.planProgram allExt (countsOfFacts normFacts) normRules).errors != [ ]
    then
      {
        proved = [ ];
        refuted = [ ];
      }
    else
      (
        posVariants:
        (
          colMap:
          (
            upperDb:
            (
              ground:
              (
                mentioned:
                (
                  verdictFacts:
                  (solved: {
                    proved = map (e: {
                      atom = map k e.atom;
                      inherit (e) stage;
                      rule = keyRule e.rule;
                    }) solved.certificate.true;
                    refuted = map (e: {
                      atom = map k e.atom;
                      inherit (e) stage;
                    }) solved.certificate.false;
                  })
                    (
                      solveRules (
                        ground
                        ++ map (f: {
                          head = f;
                          pos = [ ];
                          neg = [ ];
                        }) verdictFacts
                      )
                    )
                )
                  (b.filter (f: mentioned ? ${k f}) normFacts)
              )
                (h.keySet (map k (b.concatMap (r: [ r.head ] ++ r.pos ++ r.neg) ground)))
            )
              (
                b.attrValues (
                  index (b.concatLists (h.zipWith (groundRuleForCert allExt upperDb) normRules posVariants))
                )
              )
          )
            (posClosureStep allExt colMap posVariants (initDb colMap normFacts))
        )
          (colsByRel (planIdxSpecs posVariants))
      )
        (map (r: plan.planVariant allExt { } (-1) { } (-1) (stripNegFromRule r)) normRules);

  leanVerdict =
    ext: rules: facts:
    (allExt: normRules: normFacts: hasAggs: {
      rules = map (r: keyRule (exportRuleForLean r)) normRules;
      facts = map (map k) normFacts;
      externals = map k (b.attrNames allExt ++ h.optional hasAggs "aggregate");
      certificate = leanCertFor allExt normRules normFacts hasAggs;
    })
      (comparisons // ext)
      (map ruleNorm rules)
      (b.attrValues (index (map atom facts)))
      (b.any (r: (r.aggs or [ ]) != [ ]) rules);
in
{
  inherit
    mkVar
    comparisons
    term
    atom
    ruleNorm
    solveRules
    solveProgram
    solveProgramWith
    verifyCertificate
    leanVerdict
    why
    proof
    whyNot
    judge
    count
    sum
    min
    max
    ;
}
