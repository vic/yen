# Tupu-inspired pure-Nix Datalog engine:
# - Rows live in tables with lazy views: only the views and indexes that a plan reads are built
# - A rule over one variable is set algebra on attribute sets; any other rule joins bound columns first
# - Stratified waves run once, recursive strata run semi-naive rounds over the rows of the last round
# - Relations with equal definitions share one run; proofs are built only when a certificate reads them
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
    if !(b.isAttrs x) then
      if b.isList x then map term x else x
    else if x ? var then
      { inherit (x) var; }
    else if x ? __scope then
      x.__scope.id
    else if x ? __inst then
      {
        kind = h.renderKind x.__inst.kind;
        name = x.__inst.name;
      }
    else if x ? __kind then
      h.renderKind x.__kind
    else if x ? __aspect then
      h.renderKind x.__aspect.path
    else if x ? __kitRole then
      "krole:${x.__kitRole.kit}:${x.__kitRole.role}"
    else if x ? __assemblyRole then
      "arole:${x.__assemblyRole.assembly}:${x.__assemblyRole.role}"
    else if x ? __sink then
      "${h.renderKind x.__sink.kind}:${x.__sink.name}"
    else if x ? __field then
      "${h.renderKind x.__field.kind}:${h.renderKind x.__field.path}"
    else
      x;

  atom = x: map term (x.atom or x);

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

  # ── Relation tables ──
  # `rows` are sorted by key. Every view is lazy: a view that no plan reads costs nothing.
  # `unary` holds the values of the one-column rows by key; `idx` holds the column indexes of the plans.
  valuesAt =
    c: rows:
    b.listToAttrs (
      map (row: {
        name = k (b.elemAt row c);
        value = b.elemAt row c;
      }) rows
    );

  keyAt =
    cols:
    if b.length cols == 1 then
      row: k (b.elemAt row (b.head cols))
    else
      row: k (map (b.elemAt row) cols);

  # Rows grouped by their `key` columns, then `of`: the values these columns share, or `by`: rows
  # grouped by these columns. A row of another size, or one whose `same` columns differ, is left out.
  indexBy =
    rows: spec:
    (
      rowKey:
      b.mapAttrs (
        _: rs:
        if spec ? by then
          (fit: if spec.by == [ ] then fit else b.groupBy (keyAt spec.by) fit) (
            if spec.same == [ ] then
              rs
            else
              b.filter (row: b.all (cs: b.elemAt row (b.head cs) == b.elemAt row (b.elemAt cs 1)) spec.same) rs
          )
        else
          valuesAt (b.head spec.of) (
            if b.length spec.of == 1 then
              rs
            else
              b.filter (row: b.all (c: b.elemAt row c == b.elemAt row (b.head spec.of)) spec.of) rs
          )
      ) (b.groupBy (row: if b.length row == spec.size then rowKey row else "") rows)
    )
      (
        if spec.key == [ ] then
          _: "[]"
        else if b.length spec.key == 1 then
          (c: row: k [ (b.elemAt row c) ]) (b.head spec.key)
        else
          row: k (map (b.elemAt row) spec.key)
      );

  unaryOf =
    rows:
    b.listToAttrs (
      b.concatMap (
        row:
        if b.length row == 2 then
          [
            {
              name = k (b.elemAt row 1);
              value = b.elemAt row 1;
            }
          ]
        else
          [ ]
      ) rows
    );

  tableOf =
    specs: set:
    (rows: {
      inherit rows set;
      unary = unaryOf rows;
      idx = b.mapAttrs (_: indexBy rows) specs;
    })
      (b.attrValues set);

  # Facts in any order, maybe twice. A set view reads them as they come; a join needs sorted rows.
  factTable =
    specs: facts:
    (
      set:
      (rows: {
        inherit rows set;
        unary = unaryOf facts;
        idx = b.mapAttrs (_: spec: indexBy (if spec ? of then facts else rows) spec) specs;
      })
        (b.attrValues set)
    )
      (index facts);

  # A table whose rows are all `rel v … v`: `dom` holds the values by key.
  domTable =
    specs: grp: dom:
    (rows: {
      inherit rows dom;
      inherit (grp) width;
      set = index rows;
      unary = if grp.width == 1 then dom else { };
      idx = b.mapAttrs (_: indexBy rows) specs;
    })
      (map (v: [ grp.rel ] ++ b.genList (_: v) grp.width) (b.attrValues dom));
  contentTable = specs: grp: if grp.width == 0 then tableOf specs else domTable specs grp;

  tablesOf = specs: b.mapAttrs (rel: factTable (specs.${rel} or { }));

  holdsIn =
    db: a:
    db ? ${b.head a}
    && (
      if b.length a == 2 then db.${b.head a}.unary ? ${k (b.elemAt a 1)} else db.${b.head a}.set ? ${k a}
    );

  # ── Rule execution ──
  # `cx`: { ext; full; delta; }, the external predicates, all rows, and the rows of the last round.
  domainIn =
    db: p:
    if !(db ? ${p.rel}) then
      { }
    else if p.width == 1 then
      db.${p.rel}.unary
    else if p.width != 0 && db.${p.rel} ? dom then
      if db.${p.rel}.width == p.width then db.${p.rel}.dom else { }
    else
      # a plan without its index is a bug: it must fail, not answer `no rows`
      (groups: groups.${p.key} or { }) db.${p.rel}.idx.${p.name};

  # The values of the one variable: intersect the domains, then remove the banned and the failing ones.
  valuesOf =
    cx: s:
    (
      kept:
      if s.tests == [ ] then
        kept
      else
        b.removeAttrs kept (
          b.filter (
            key:
            !(b.all (
              t: (cx.ext.${t.rel} (map (x: if x ? var then kept.${key} else x) t.args) == true) == t.want
            ) s.tests)
          ) (b.attrNames kept)
        )
    )
      (
        (doms: b.removeAttrs (b.foldl' b.intersectAttrs (b.head doms) (b.tail doms))) (
          h.optional (s.delta != null) (domainIn cx.delta (b.elemAt s.reads s.delta))
          ++ map (domainIn cx.full) s.reads
        ) (b.concatMap (p: b.attrNames (domainIn cx.full p)) s.bans)
      );

  # An environment stores matched rows; `bound` says which row and column holds each variable.
  valueIn =
    bound: env: t:
    if t ? var then b.elemAt env.${bound.${t.var}.at} bound.${t.var}.col else t;

  joinStep =
    bound: step: groups: envs:
    if !(groups ? ${step.key}) then
      [ ]
    else if step.vars == [ ] then
      b.concatMap (env: map (row: env // { ${step.at} = row; }) groups.${step.key}) envs
    else if b.length step.vars == 1 then
      (
        rows: at: col:
        b.concatMap (
          env: map (row: env // { ${step.at} = row; }) (rows.${k (b.elemAt env.${at} col)} or [ ])
        ) envs
      )
        groups.${step.key}
        bound.${b.head step.vars}.at
        bound.${b.head step.vars}.col
    else
      (
        rows: places:
        b.concatMap (
          env:
          map (row: env // { ${step.at} = row; }) (
            rows.${k (map (p: b.elemAt env.${p.at} p.col) places)} or [ ]
          )
        ) envs
      )
        groups.${step.key}
        (map (v: bound.${v}) step.vars);

  memberStep =
    cx: bound: step: envs:
    if step.domain == null then
      b.filter (env: holdsIn cx.${step.db} (map (valueIn bound env) step.atom) == step.want) envs
    else
      (
        domain: at: col:
        b.filter (env: domain ? ${k (b.elemAt env.${at} col)} == step.want) envs
      )
        (domainIn cx.${step.db} step.domain)
        bound.${b.head step.vars}.at
        bound.${b.head step.vars}.col;

  aggValue =
    op: values:
    if op == "count" then
      b.length values
    else if op == "sum" then
      b.foldl' b.add 0 values
    else
      b.foldl' (m: x: if (if op == "min" then x < m else m < x) then x else m) (b.head values) values;

  aggStep =
    cx: bound: step: env:
    (
      envs:
      if envs == [ ] && (step.op == "min" || step.op == "max") then
        [ ]
      else
        (
          value:
          if step.isBound then
            h.optional (valueIn bound env { var = step.out; } == value) env
          else
            [ (env // { ${step.out} = [ value ]; }) ]
        )
          (
            aggValue step.op (
              if step.op == "count" then envs else map (e: valueIn step.sub.bound e step.expr) envs
            )
          )
    )
      (b.foldl' (runStep cx step.sub.bound) [ env ] step.sub.steps);

  runStep =
    cx: bound: envs: step:
    if envs == [ ] then
      envs
    else if step.kind == "join" then
      if cx.${step.db} ? ${step.rel} then
        joinStep bound step cx.${step.db}.${step.rel}.idx.${step.name} envs
      else
        [ ]
    else if step.kind == "member" then
      memberStep cx bound step envs
    else if step.kind == "test" then
      b.filter (env: (cx.ext.${step.rel} (map (valueIn bound env) step.args) == true) == step.want) envs
    else if step.kind == "bind" then
      map (env: env // { ${step.var} = [ (valueIn bound env step.src) ]; }) envs
    else
      b.concatMap (aggStep cx bound step) envs;

  envsOf = cx: v: b.foldl' (runStep cx v.body.bound) [ { } ] v.body.steps;

  # One lookup `variable -> value` per match, in match order.
  lookupsOf =
    v: m:
    if m ? dom then
      map (x: _: x) (b.attrValues m.dom)
    else
      map (env: x: b.elemAt env.${v.body.bound.${x}.at} v.body.bound.${x}.col) m.envs;
  fill = look: map (t: if t ? var then look t.var else t);

  # What one plan derives, by key: the head variable for a relation with a width, else whole atoms.
  derivedBy =
    width: v: m:
    if width == 0 then
      index (map (look: fill look v.rule.head) (lookupsOf v m))
    else
      m.dom or ((at: col: index (map (env: b.elemAt env.${at} col) m.envs)) v.body.bound.${v.var}.at
        v.body.bound.${v.var}.col
      );

  proofsBy =
    width: v: m:
    map (
      look:
      (head: {
        name = k (if width == 0 then head else b.elemAt head 1);
        value = {
          atom = head;
          rule = {
            inherit head;
            pos = map (fill look) v.pos;
            neg = map (fill look) v.neg;
          };
        };
      })
        (fill look v.rule.head)
    ) (lookupsOf v m);

  # A relation with the rules of its leader reuses the matches, with its own atoms in the proofs.
  runsLike =
    leader: rules:
    h.zipWith (run: rule: {
      inherit (run) m;
      v = run.v // {
        inherit rule;
        inherit (rule) pos neg;
      };
    }) leader.runs rules;

  # What the runs of one relation derive, by key.
  derivedOf =
    width: runs:
    if runs == [ ] then
      { }
    else if b.length runs == 1 then
      derivedBy width (b.head runs).v (b.head runs).m
    else if b.length runs == 2 then
      derivedBy width (b.head runs).v (b.head runs).m
      // derivedBy width (b.elemAt runs 1).v (b.elemAt runs 1).m
    else
      b.zipAttrsWith (_: vs: b.elemAt vs (b.length vs - 1)) (map (run: derivedBy width run.v run.m) runs);

  # The view of a table whose keys match the keys of a group with this width.
  keysOf =
    width: tab:
    if width == 0 then
      tab.set
    else if width == 1 then
      tab.unary
    else
      tab.dom;

  # The proofs of the new rows; lazy, because only a certificate reads them.
  proofsOf =
    tab:
    b.attrValues (
      b.intersectAttrs tab.fresh (
        b.listToAttrs (b.concatMap (run: proofsBy tab.width run.v run.m) tab.runs)
      )
    );

  # The table of a relation after a round: `fresh` holds the new rows by key.
  # `now` is the database of this round: a leader can be in the same wave.
  waveTable =
    cx: specs: now: grp:
    if grp ? leader then
      followerTable (specs.${grp.rel} or { }) now.${grp.leader} grp
    else
      (
        runs:
        (
          fresh:
          (
            if !(cx.full ? ${grp.rel}) then
              contentTable (specs.${grp.rel} or { }) grp fresh
            else if cx.full.${grp.rel} ? dom then
              domTable (specs.${grp.rel} or { }) grp (cx.full.${grp.rel}.dom // fresh)
            else
              tableOf (specs.${grp.rel} or { }) (cx.full.${grp.rel}.set // (contentTable { } grp fresh).set)
          )
          // {
            inherit (grp) rel width;
            inherit runs fresh;
          }
        )
          (
            if cx.full ? ${grp.rel} then
              b.removeAttrs (derivedOf grp.width runs) (b.attrNames (keysOf grp.width cx.full.${grp.rel}))
            else
              derivedOf grp.width runs
          )
      )
        (
          map (v: {
            inherit v;
            m = if v.single == null then { envs = envsOf cx v; } else { dom = valuesOf cx v.single; };
          }) grp.variants
        );

  followerTable =
    specs: leader: grp:
    (tab: contentTable specs tab tab.fresh // tab) {
      inherit (grp) rel;
      inherit (leader) width;
      runs = runsLike leader grp.rules;
      fresh = if leader.width == 0 then derivedOf 0 (runsLike leader grp.rules) else leader.fresh;
    };

  tablesBy =
    f: groups:
    b.listToAttrs (
      map (grp: {
        name = grp.rel;
        value = f grp;
      }) groups
    );

  countFresh = tables: b.foldl' (acc: tab: acc + b.length (b.attrNames tab.fresh)) 0 tables;

  # Proofs of one round in key order: relations sort like the keys of their atoms.
  stagedProofs =
    stage: tables:
    map (p: p // { inherit stage; }) (
      b.concatLists (
        b.attrValues (
          b.listToAttrs (
            map (tab: {
              name = k tab.rel;
              value = proofsOf tab;
            }) tables
          )
        )
      )
    );

  # One round: the tables of `groups` over `st.db`. `next` continues when the round added rows.
  roundOf =
    cx: tables: st: idle: next:
    (
      count:
      if st.derived + count > cx.budget then
        st // { budgetHit = true; }
      else if count == 0 then
        idle (st // { db = st.db // tables; })
      else
        next (
          st
          // {
            db = st.db // tables;
            derived = st.derived + count;
            stage = st.stage + 1;
            prov = st.prov ++ stagedProofs st.stage (b.attrValues tables);
          }
        ) tables
    )
      (countFresh (b.attrValues tables));

  tablesAfter =
    cx: groups: st:
    h.fix (
      tables:
      tablesBy (waveTable {
        inherit (cx) ext;
        inherit (st) delta;
        full = st.db;
      } cx.specs (st.db // tables)) groups
    );

  # Semi-naive rounds: each delta plan reads one recursive atom from the rows of the last round.
  recurse =
    cx: groups: st: tables:
    (
      next:
      roundOf cx (tablesAfter cx groups next) next (last: last // { stage = last.stage + 1; }) (
        recurse cx groups
      )
    )
      (
        st
        // {
          delta = b.mapAttrs (rel: tab: contentTable (cx.specs.${rel} or { }) tab tab.fresh) tables;
        }
      );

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

  # Ground an unstratified SCC over the closure of its rules without negated relations.
  # Every ground instance keeps the negated relations of its rule, for exact VRS 3-valued WFS!
  closureOf =
    ext: planned: db:
    (round: if countFresh (b.attrValues round) == 0 then db else closureOf ext planned (db // round)) (
      tablesBy (waveTable {
        inherit ext;
        full = db;
      } planned.specs db) planned.groups
    );

  # Ground instances of `rules` over that closure from `db`. The external predicates are decided here.
  groundRules =
    ext: rules: db:
    (
      planned:
      (
        full:
        b.concatLists (
          h.zipWith (
            rule: v:
            map (env: {
              head = map (valueIn v.body.bound env) rule.head;
              pos = map (map (valueIn v.body.bound env)) v.pos;
              neg = map (map (valueIn v.body.bound env)) (b.filter (a: !(ext ? ${b.head a})) rule.neg);
            }) (envsOf { inherit ext full; } v)
          ) rules planned.variants
        )
      )
        (
          closureOf ext planned (
            b.mapAttrs (
              rel: tab: tab // { idx = b.mapAttrs (_: indexBy tab.rows) (planned.specs.${rel} or { }); }
            ) db
          )
        )
    )
      (plan.planPositive ext db rules);

  factRule = head: {
    inherit head;
    pos = [ ];
    neg = [ ];
  };

  rowsOf = db: b.concatLists (h.mapAttrsToList (_: tab: tab.rows) db);

  withRows =
    specs: db: rows:
    db
    // b.mapAttrs (rel: rs: tableOf (specs.${rel} or { }) ((db.${rel}.set or { }) // index rs)) (
      b.groupBy b.head rows
    );

  runUnstratified =
    ext: specs: stratum: st:
    (
      ground:
      (
        solved: inScc:
        st
        // {
          db = withRows specs st.db (b.filter (a: inScc ? ${b.head a}) solved.model.true);
          undefined = st.undefined ++ b.filter (a: inScc ? ${b.head a}) solved.model.undefined;
          stage = st.stage + 1;
          prov =
            st.prov
            ++ map (e: {
              inherit (e) atom rule;
              stage = st.stage + e.stage;
            }) (b.filter (e: inScc ? ${b.head e.atom}) solved.certificate.true);
          wfsCerts = st.wfsCerts ++ [
            {
              rules = ground;
              inherit (solved) certificate;
            }
          ];
        }
      )
        (solveRules ground)
        stratum.scc
    )
      (map factRule (rowsOf st.db) ++ groundRules ext stratum.rules st.db);

  # ── Top-level Tupu-inspired solver ──
  execAllStrata =
    cx: st: stratum:
    if st.budgetHit then
      st
    else if stratum ? groups then
      roundOf cx (tablesAfter cx stratum.groups st) st (idle: idle) (next: _: next)
    else if stratum.hasNegCycle then
      runUnstratified cx.ext cx.specs stratum st
    else
      roundOf cx (tablesAfter cx stratum.naive st) st (idle: idle) (recurse cx stratum.delta);

  # Atoms of every relation in key order: relations sort like the keys of their atoms.
  atomsIn =
    db:
    b.concatLists (
      b.attrValues (
        b.listToAttrs (
          map (rel: {
            name = k rel;
            value = db.${rel}.rows;
          }) (b.attrNames db)
        )
      )
    );

  buildResult =
    budget: facts: final:
    (undef: {
      inherit (final) db prov wfsCerts;
      errors = h.optional final.budgetHit (
        h.errWith "datalog" "Datalog derivation exceeded budget (${toString budget} rows)" {
          code = "datalog-budget";
          inherit budget;
          fix = "check for runaway recursion or raise the budget";
        }
      );
      model = {
        true = atomsIn final.db;
        undefined = h.uniqBy k final.undefined;
        false = [ ];
        holds = a: holdsIn final.db (atom a);
        isUndefined = a: undef ? ${k (atom a)};
      };
      certificate = {
        true =
          map (f: {
            atom = f;
            stage = 0;
            rule = factRule f;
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
                b.filter (a: !(holdsIn final.db a) && !(undef ? ${k a})) (b.concatMap (p: p.rule.neg) final.prov)
              )
            );
      };
      rules = map factRule facts ++ map (p: p.rule) final.prov;
    })
      (index final.undefined);

  # Solve normalized rules. `edb` holds the fact rows per relation: only the relations that a rule
  # reads are built. `facts` is the same set as one list, for the certificate.
  solve =
    {
      ext ? { },
      budget ? 100000,
      edb,
      facts,
    }:
    rules:
    (
      allExt:
      (
        planned:
        if planned.errors != [ ] then
          {
            db = tablesOf { } edb;
            prov = [ ];
            wfsCerts = [ ];
            inherit (planned) errors;
            model = {
              true = facts;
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
          buildResult budget facts (
            b.foldl'
              (execAllStrata {
                ext = allExt;
                inherit budget;
                specs = planned.specs;
              })
              {
                db = tablesOf planned.specs edb;
                delta = { };
                derived = 0;
                stage = 1;
                prov = [ ];
                undefined = [ ];
                wfsCerts = [ ];
                budgetHit = false;
              }
              planned.strata
          )
      )
        (plan.planProgram allExt (countsOf edb) rules)
    )
      (comparisons // ext);

  # A relation without rows counts like an unknown one.
  countsOf = b.mapAttrs (_: rows: if rows == [ ] then 100 else b.length rows);

  solveProgramWith =
    opts: rules: facts:
    (
      atoms:
      solve (
        opts
        // {
          edb = b.groupBy b.head atoms;
          facts = atoms;
        }
      ) (map ruleNorm rules)
    )
      (map atom facts);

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
    verifyWith cert (index (map normCertRule rules)) (b.groupBy (r: k r.head) (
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
      (index model.true)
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
    proofIn (ruleOfAtom cert) (index model.undefined) (atom target);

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
    whyNotFrom (index model.true) (index model.undefined) (b.filter (r: r.head == atom target) rules) (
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
    allExt: normRules: edb: hasAggs:
    if
      normRules == [ ] || hasAggs || (plan.planProgram allExt (countsOf edb) normRules).errors != [ ]
    then
      {
        proved = [ ];
        refuted = [ ];
      }
    else
      (
        ground:
        (
          mentioned:
          (solved: {
            proved = map (e: {
              atom = map k e.atom;
              stage = e.stage;
              rule = keyRule e.rule;
            }) solved.certificate.true;
            refuted = map (e: {
              atom = map k e.atom;
              stage = e.stage;
            }) solved.certificate.false;
          })
            (
              solveRules (
                ground ++ map factRule (b.filter (f: mentioned ? ${k f}) (b.concatLists (b.attrValues edb)))
              )
            )
        )
          (h.keySet (map k (b.concatMap (r: [ r.head ] ++ r.pos ++ r.neg) ground)))
      )
        (b.attrValues (index (groundRules allExt normRules (tablesOf { } edb))));

  leanVerdict =
    ext: rules: facts:
    (allExt: normRules: normFacts: hasAggs: {
      rules = map (r: keyRule (exportRuleForLean r)) normRules;
      facts = map (map k) normFacts;
      externals = map k (b.attrNames allExt ++ h.optional hasAggs "aggregate");
      certificate = leanCertFor allExt normRules (b.groupBy b.head normFacts) hasAggs;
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
    solve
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
