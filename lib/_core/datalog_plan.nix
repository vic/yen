# Datalog compiler: strata, safety checks, and one plan per rule.
# - Kosaraju SCCs give the strata; consecutive independent strata merge into one wave
# - `single`: a rule with one variable is set algebra on the values of that variable
# - `body`: any other rule is a list of join steps, bound columns first, filters as early as possible
# - `specs`: the column indexes that the plans read, per relation
self:
let
  b = builtins;
  h = self._core.helpers;
  g = self._core.graphs;
  k = b.toJSON;

  isVar = t: t ? var;
  varsOf = atom: map (t: t.var) (b.filter isVar atom);
  bodyOf = r: r.pos ++ r.neg ++ b.concatMap (ag: ag.pos ++ ag.neg) r.aggs;

  # Argument columns of an atom: `[ 1 … n ]`; column 0 is the relation.
  columns = n: b.genList (i: i + 1) n;
  columnTable = b.genList columns 8;
  columnsOf =
    atom:
    if b.length atom <= b.length columnTable then
      b.elemAt columnTable (b.length atom - 1)
    else
      columns (b.length atom - 1);

  # ── Strata ──
  # relation -> { atoms; deps; isPlain; }: the relations its rules read, in rule order and as a set.
  # `isPlain`: no rule has an aggregate or an external predicate.
  readsOf =
    ext:
    b.mapAttrs (
      _: rules:
      (
        allBody:
        (
          atomNames:
          (deps: {
            inherit atomNames deps;
            depNames = b.attrNames deps;
            isPlain = b.all (r: r.aggs == [ ]) rules && b.length atomNames == b.length allBody;
          })
            (
              b.listToAttrs (
                map (name: {
                  inherit name;
                  value = null;
                }) atomNames
              )
            )
        )
          (b.filter (rel: !(ext ? ${rel})) (map b.head allBody))
      )
        (b.concatMap bodyOf rules)
    );

  # Depth first over the sorted relations. A relation joins the current wave unless it reads a member
  # of it. Meeting a relation that is still `open` is a cycle.
  visit =
    reads: st: name:
    if st.seen ? ${name} then
      st
    else if !(reads ? ${name}) then
      st
      // {
        seen = st.seen // {
          ${name} = null;
        };
        wave = st.wave ++ [ name ];
        members = st.members // {
          ${name} = null;
        };
      }
    else
      (
        read:
        (
          open: deps:
          (
            inner:
            (joins: {
              cyclic = inner.cyclic || b.intersectAttrs deps open != { };
              seen = inner.seen // {
                ${name} = null;
              };
              inherit (st) open;
              waves = if joins then inner.waves else inner.waves ++ [ { rels = inner.wave; } ];
              wave = if joins then inner.wave ++ [ name ] else [ name ];
              members = (if joins then inner.members else { }) // {
                ${name} = null;
              };
            })
              (b.intersectAttrs deps inner.members == { })
          )
            (
              if b.all (d: st.seen ? ${d}) read.depNames then
                st
              else
                b.foldl' (visit reads) (
                  st
                  // {
                    inherit open;
                    seen = st.seen // {
                      ${name} = null;
                    };
                  }
                ) read.depNames
            )
        )
          (st.open // { ${name} = null; })
          read.deps
      )
        reads.${name};

  # With recursion the components come from Kosaraju; a recursive one is a stratum of its own.
  componentStep =
    reads: acc: rels:
    if b.length rels > 1 || b.elem (b.head rels) (reads.${b.head rels} or [ ]) then
      {
        waves = acc.waves ++ [
          { rels = acc.wave; }
          {
            inherit rels;
            scc = h.keySet rels;
          }
        ];
        wave = [ ];
        members = { };
      }
    else if b.any (rel: acc.members ? ${rel}) (reads.${b.head rels} or [ ]) then
      {
        waves = acc.waves ++ [ { rels = acc.wave; } ];
        wave = rels;
        members.${b.head rels} = true;
      }
    else
      {
        inherit (acc) waves;
        wave = acc.wave ++ rels;
        members = acc.members // {
          ${b.head rels} = true;
        };
      };

  noWaves = {
    waves = [ ];
    wave = [ ];
    members = { };
  };
  wavesOf =
    reads:
    (acc: acc.waves ++ [ { rels = acc.wave; } ]) (
      (
        acc:
        if acc.cyclic then
          (names: b.foldl' (componentStep names) noWaves (g.sccs names)) (
            b.mapAttrs (_: read: read.depNames) reads
          )
        else
          acc
      )
        (
          b.foldl' (visit reads) (
            noWaves
            // {
              seen = { };
              open = { };
              cyclic = false;
            }
          ) (b.attrNames (b.zipAttrsWith (_: _: null) ([ reads ] ++ map (r: r.deps) (b.attrValues reads))))
        )
    );

  # ── One-variable rules ──
  # Columns of an atom over the one variable `v`: `key` columns hold constants, `of` columns hold `v`.
  # `width` counts the columns when all of them hold `v`. Null: the atom has another shape.
  patternOf =
    v: atom:
    if b.length atom == 2 then
      if (b.elemAt atom 1).var or null == v then
        {
          rel = b.head atom;
          width = 1;
        }
      else
        null
    else
      (
        cols:
        if cols.right == [ ] || b.any (c: (b.elemAt atom c).var != v) cols.right then
          null
        else
          indexed atom cols.wrong {
            of = cols.right;
          }
          // {
            width = if cols.wrong == [ ] then b.length atom - 1 else 0;
          }
      )
        (b.partition (c: b.elemAt atom c ? var) (columnsOf atom));

  # How a plan reads an index: `name` and `value` declare it, `key` picks the group of the constants.
  indexed =
    atom: constCols: extra:
    (value: {
      rel = b.head atom;
      key = k (map (b.elemAt atom) constCols);
      name = k value;
      inherit value;
    })
      (
        extra
        // {
          size = b.length atom;
          key = constCols;
        }
      );

  testOf = want: atom: {
    inherit want;
    rel = b.head atom;
    args = b.tail atom;
  };

  singleOf =
    v: pos: neg:
    (
      reads: bans:
      if
        reads == [ ]
        || b.elem null reads
        || b.elem null bans
        || b.any (atom: b.head atom == "eq" || b.any (x: x != v) (varsOf atom)) (pos.right ++ neg.right)
      then
        null
      else
        {
          inherit reads bans;
          tests = map (testOf true) pos.right ++ map (testOf false) neg.right;
        }
    )
      (map (patternOf v) pos.wrong)
      (map (patternOf v) neg.wrong);

  # The one variable of a rule head, and the head width when the head is `rel v … v`.
  headOf =
    atom:
    if b.length atom == 2 && b.elemAt atom 1 ? var then
      {
        inherit (b.elemAt atom 1) var;
        width = 1;
      }
    else
      (
        vars:
        if vars == [ ] || b.any (x: x != b.head vars) vars then
          {
            var = null;
            width = 0;
          }
        else
          {
            var = b.head vars;
            width = if b.length vars == b.length atom - 1 then b.length vars else 0;
          }
      )
        (varsOf atom);

  # ── Join steps ──
  # `bound` maps a variable to `{ at; col; }`: column `col` of the row stored under `at`.
  itemsOf =
    cx: atoms:
    b.genList (i: {
      inherit i;
      atom = b.elemAt atoms i;
      vars = varsOf (b.elemAt atoms i);
      weight = weightOf cx (b.elemAt atoms i) (cx.counts.${b.head (b.elemAt atoms i)} or 100);
    }) (b.length atoms);

  isBound = bound: x: b.all (v: bound ? ${v}) x.vars;
  isFree = bound: t: t ? var && !(bound ? ${t.var});

  # `eq` with exactly one free side binds that side.
  bindsEq =
    bound: x:
    b.head x.atom == "eq"
    && b.length x.atom == 3
    && isFree bound (b.elemAt x.atom 1) != isFree bound (b.elemAt x.atom 2);

  bindEq =
    st: x:
    (var: src: {
      inherit (st)
        pos
        bans
        negs
        errors
        delta
        ;
      tests = b.filter (y: y.i != x.i) st.tests;
      bound = st.bound // {
        ${var} = {
          at = var;
          col = 0;
        };
      };
      steps = st.steps ++ [
        {
          kind = "bind";
          inherit var src;
        }
      ];
    })
      (if isFree st.bound (b.elemAt x.atom 1) then (b.elemAt x.atom 1).var else (b.elemAt x.atom 2).var)
      (if isFree st.bound (b.elemAt x.atom 1) then b.elemAt x.atom 2 else b.elemAt x.atom 1);

  stepTest = want: x: testOf want x.atom // { kind = "test"; };

  # A bound atom over one variable is a lookup in its domain; any other bound atom is a row lookup.
  stepMember = want: db: x: {
    kind = "member";
    inherit want db;
    inherit (x) atom vars;
    domain = if oneVar x.vars then patternOf (b.head x.vars) x.atom else null;
  };
  oneVar = vars: vars != [ ] && b.all (v: v == b.head vars) vars;

  # Every filter and negation whose variables are bound runs before the next join.
  settle =
    st:
    if st.tests == [ ] && st.bans == [ ] && st.negs == [ ] then
      st
    else
      (
        binds:
        if binds != [ ] then
          settle (bindEq st (b.head binds))
        else
          (
            tests: bans: negs:
            st
            // {
              tests = tests.wrong;
              bans = bans.wrong;
              negs = negs.wrong;
              steps =
                st.steps
                ++ map (stepTest true) tests.right
                ++ map (stepTest false) bans.right
                ++ map (stepMember false "full") negs.right;
            }
          )
            (b.partition (isBound st.bound) st.tests)
            (b.partition (isBound st.bound) st.bans)
            (b.partition (isBound st.bound) st.negs)
      )
        (b.filter (bindsEq st.bound) st.tests);

  # An atom that shares a bound variable first: any other one multiplies the environments.
  # Then the most bound columns, then relations outside the recursion, then the fewest facts.
  weightOf =
    cx: atom: facts:
    (b.length atom - 1) * 1000000 + (if cx.scc ? ${b.head atom} then 0 else 100000)
    - (if facts > 90000 then 90000 else facts);
  score =
    bound: x:
    (free: x.weight - free * 1000000 + (if free == 0 || free < b.length x.vars then 1000000000 else 0))
      (b.length (b.filter (v: !(bound ? ${v})) x.vars));

  pick =
    st:
    if st.delta != null then
      b.elemAt st.pos st.delta
    else if b.length st.pos == 1 then
      b.head st.pos
    else
      (b.foldl'
        (
          best: x:
          (
            n:
            if n > best.n then
              {
                inherit n x;
              }
            else
              best
          )
            (score st.bound x)
        )
        {
          n = -1000000;
          x = null;
        }
        st.pos
      ).x;

  readFrom = st: if st.delta == null then "full" else "delta";

  joinWith =
    st: x: cols: freeCols: at:
    (
      binds:
      st
      // {
        delta = null;
        pos = b.filter (y: y.i != x.i) st.pos;
        bound = st.bound // binds;
        steps = st.steps ++ [
          (
            indexed x.atom cols.wrong {
              by = cols.right;
              # a variable twice in one atom: both columns must agree
              same =
                if b.length (b.attrNames binds) == b.length freeCols then
                  [ ]
                else
                  map (c: [
                    c
                    binds.${(b.elemAt x.atom c).var}.col
                  ]) freeCols;
            }
            // {
              kind = "join";
              db = readFrom st;
              vars = map (c: (b.elemAt x.atom c).var) cols.right;
              inherit at;
            }
          )
        ];
      }
    )
      (
        b.listToAttrs (
          map (col: {
            name = (b.elemAt x.atom col).var;
            value = { inherit at col; };
          }) freeCols
        )
      );

  join =
    st: x:
    (
      cols:
      if cols.wrong == [ ] then
        st
        // {
          delta = null;
          pos = b.filter (y: y.i != x.i) st.pos;
          steps = st.steps ++ [ (stepMember true (readFrom st) x) ];
        }
      else
        joinWith st x (b.partition (c: b.elemAt x.atom c ? var) cols.right) cols.wrong
          (b.elemAt x.atom (b.head cols.wrong)).var
    )
      (b.partition (c: !(isFree st.bound (b.elemAt x.atom c))) (columnsOf x.atom));

  order = st0: (st: if st.pos == [ ] then st else order (join st (pick st))) (settle st0);

  aggregate =
    cx: st: ag:
    (
      sub:
      st
      // {
        steps = st.steps ++ [
          {
            kind = "agg";
            inherit (ag) op expr;
            out = ag.out.var;
            isBound = st.bound ? ${ag.out.var};
            inherit sub;
          }
        ];
        bound = {
          ${ag.out.var} = {
            at = ag.out.var;
            col = 0;
          };
        }
        // st.bound;
        errors = st.errors ++ sub.errors;
      }
    )
      (
        planBody cx {
          pos = b.partition cx.isExt ag.pos;
          neg = b.partition cx.isExt ag.neg;
          inherit (st) bound;
          aggs = [ ];
          delta = null;
        }
      );

  unsafeAtoms =
    st:
    map (
      x:
      h.errWith "datalog" "unsafe literal `${b.head x.atom}` uses unbound variable(s)" {
        code = "unsafe-rule";
        atom = x.atom;
        fix = "bind every variable in a positive atom before negating or comparing it";
      }
    ) (st.negs ++ st.tests ++ st.bans);

  planBody =
    cx: q:
    (st: {
      inherit (st) steps bound;
      errors = st.errors ++ unsafeAtoms st;
    })
      (
        settle (
          b.foldl' (aggregate cx) (order {
            inherit (q) bound delta;
            pos = itemsOf cx q.pos.wrong;
            tests = itemsOf cx q.pos.right;
            bans = itemsOf cx q.neg.right;
            negs = itemsOf cx q.neg.wrong;
            steps = [ ];
            errors = [ ];
          }) q.aggs
        )
      );

  unboundHeads =
    rule: bound:
    map (
      v:
      h.errWith "datalog"
        "head variable `${v}` in `${b.head rule.head}` is not bound by any positive atom"
        {
          code = "unsafe-rule";
          head = rule.head;
          var = v;
          fix = "bind `${v}` in `pos` or an aggregate before using it in the rule head";
        }
    ) (b.filter (v: !(bound ? ${v})) (h.uniqStrings (varsOf rule.head)));

  # ── Rule, stratum, program ──
  planWith =
    cx: delta: rule: head: pos: neg:
    (single: body: {
      inherit rule single body;
      parts = { inherit pos neg; };
      inherit (head) var width;
      rel = b.head rule.head;
      pos = pos.wrong;
      neg = neg.wrong;
      errors = if single != null then [ ] else body.errors ++ unboundHeads rule body.bound;
    })
      (
        if rule.aggs != [ ] || head.var == null then
          null
        else
          (one: if one == null then null else one // { inherit delta; }) (singleOf head.var pos neg)
      )
      (
        planBody cx {
          inherit (rule) aggs;
          inherit pos neg delta;
          bound = { };
        }
      );

  # `delta` is the positive atom to read from the rows of the last round, or null.
  planVariant =
    cx: delta: rule:
    planWith cx delta rule (headOf rule.head) (b.partition cx.isExt rule.pos) (
      b.partition cx.isExt rule.neg
    );

  deltaVariants =
    cx: v:
    b.concatLists (
      b.genList (
        i:
        h.optional (cx.scc ? ${b.head (b.elemAt v.pos i)}) (
          v
          // {
            single = if v.single == null then null else v.single // { delta = i; };
            body = planBody cx {
              inherit (v.parts) pos neg;
              aggs = v.rule.aggs;
              delta = i;
              bound = { };
            };
          }
        )
      ) (b.length v.pos)
    );

  byRel = b.groupBy (v: v.rel);

  # `width` of a relation: 0 unless every rule head is `rel v … v` with that width. A wider relation
  # that also has facts keeps plain rows.
  widthOf =
    cx: rel: naive:
    if
      b.all (v: v.width == (b.head naive).width) naive
      && ((b.head naive).width == 1 || !(cx.known ? ${rel}))
    then
      (b.head naive).width
    else
      0;

  # One group of plans per head relation; `naiveOf` decides the width for every round.
  groupsOf =
    cx: naiveOf: variantsOf:
    b.attrValues (
      b.mapAttrs (rel: variants: {
        inherit rel variants;
        width = widthOf cx rel naiveOf.${rel};
      }) variantsOf
    );

  # ── Shared definitions ──
  # Two relations whose rules differ only in relation names hold the same rows when those names
  # stand for equal relations too. Only the first one, the leader, is planned and run.
  # Null: the relation has facts, or a rule with an aggregate or an external predicate.
  signatureOf =
    cx: leaderOf: rel: read: rules:
    if cx.known ? ${rel} || !read.isPlain then
      null
    else
      k [
        (
          if b.intersectAttrs read.deps leaderOf == { } then
            read.atomNames
          else
            map (n: leaderOf.${n} or n) read.atomNames
        )
        (map (r: [
          (b.tail r.head)
          (map b.tail r.pos)
          (map b.tail r.neg)
        ]) rules)
      ];

  planGroup =
    cx: rel: rules:
    (variants: {
      inherit rel variants;
      width = widthOf cx rel variants;
      errors = b.concatMap (v: v.errors) variants;
    })
      (map (planVariant cx null) rules);

  # Share equal-signature relations across an entire wave at once via `groupBy` (zero quadratic fold).
  shareWave =
    cx: reads: rulesOf: acc: rels:
    (
      part:
      (
        bySig:
        (sigResults: {
          leaders = acc.leaders // b.listToAttrs (b.concatMap (r: r.leaders) sigResults);
          leaderOf = acc.leaderOf // b.listToAttrs (b.concatMap (r: r.leaderOf) sigResults);
          groups =
            map (e: planGroup cx e.rel rulesOf.${e.rel}) part.wrong ++ b.concatMap (r: r.groups) sigResults;
        })
          (
            b.attrValues (
              b.mapAttrs (
                sig: es:
                if acc.leaders ? ${sig} && acc.leaders.${sig}.errors == [ ] then
                  (leader: {
                    leaders = [ ];
                    leaderOf = map (e: {
                      name = e.rel;
                      value = leader;
                    }) es;
                    groups = map (e: {
                      rel = e.rel;
                      inherit leader;
                      rules = rulesOf.${e.rel};
                      variants = [ ];
                      errors = [ ];
                    }) es;
                  })
                    acc.leaders.${sig}.rel
                else
                  (
                    first:
                    if first.errors == [ ] then
                      {
                        leaders = [
                          {
                            name = sig;
                            value = first;
                          }
                        ];
                        leaderOf = map (e: {
                          name = e.rel;
                          value = first.rel;
                        }) (b.tail es);
                        groups = [
                          first
                        ]
                        ++ map (e: {
                          rel = e.rel;
                          leader = first.rel;
                          rules = rulesOf.${e.rel};
                          variants = [ ];
                          errors = [ ];
                        }) (b.tail es);
                      }
                    else
                      {
                        leaders = [
                          {
                            name = sig;
                            value = first;
                          }
                        ];
                        leaderOf = [ ];
                        groups = [ first ] ++ map (e: planGroup cx e.rel rulesOf.${e.rel}) (b.tail es);
                      }
                  )
                    (planGroup cx (b.head es).rel rulesOf.${(b.head es).rel})
              ) bySig
            )
          )
      )
        (b.groupBy (e: e.sig) part.right)
    )
      (
        b.partition (e: e.sig != null) (
          map (rel: {
            inherit rel;
            sig = signatureOf cx acc.leaderOf rel reads.${rel} rulesOf.${rel};
          }) (b.filter (rel: rulesOf ? ${rel}) rels)
        )
      );

  readsRec = cx: b.any (a: cx.scc ? ${b.head a});

  # A recursive component: semi-naive rounds, or the well-founded fallback on a negation cycle.
  planRecursive =
    cx: rels: rules:
    (
      naive: hasNegCycle:
      (naiveOf: delta: {
        inherit rules hasNegCycle;
        inherit (cx) scc;
        naive = groupsOf cx naiveOf naiveOf;
        delta = groupsOf cx naiveOf (byRel delta);
        variants = naive ++ delta;
        errors =
          h.optional (b.any (r: b.any (ag: readsRec cx (ag.pos ++ ag.neg)) r.aggs) rules) (
            h.errWith "datalog"
              "cyclic dependency through aggregate in stratum `${b.concatStringsSep "," rels}`"
              {
                code = "agg-cycle";
                inherit rels;
                fix = "break recursion across `count`/`sum`/`min`/`max` aggregates";
              }
          )
          ++ b.concatMap (v: v.errors) naive;
      })
        (byRel naive)
        (if hasNegCycle then [ ] else b.concatMap (deltaVariants cx) naive)
    )
      (map (planVariant cx null) rules)
      (b.any (r: readsRec cx r.neg) rules);

  planStep =
    cx: reads: rulesOf: rules: acc: s:
    if s ? scc then
      acc
      // {
        strata = acc.strata ++ [
          (planRecursive (cx // { inherit (s) scc; }) s.rels (b.filter (r: s.scc ? ${b.head r.head}) rules))
        ];
      }
    else
      (wave: {
        inherit (wave) leaders leaderOf;
        strata =
          acc.strata
          ++ h.optional (wave.groups != [ ]) {
            inherit (wave) groups;
            variants = b.concatMap (x: x.variants) wave.groups;
            errors = b.concatMap (x: x.errors) wave.groups;
          };
      })
        (shareWave cx reads rulesOf acc s.rels);

  specsOf =
    variants:
    b.mapAttrs (_: b.listToAttrs) (
      b.groupBy (x: x.rel) (
        b.concatMap (
          v:
          if v.single != null then
            b.filter (p: p ? name) (v.single.reads ++ v.single.bans)
          else
            stepSpecs v.body
        ) variants
      )
    );
  stepSpecs =
    body:
    b.concatMap (
      step:
      if step.kind == "join" then
        [ step ]
      else if step.kind == "member" then
        h.optional (step.domain ? name) step.domain
      else if step.kind == "agg" then
        stepSpecs step.sub
      else
        [ ]
    ) body.steps;

  # `known` holds the relations that have rows before any rule runs.
  context = ext: known: counts: {
    inherit ext known counts;
    isExt = a: ext ? ${b.head a};
    scc = { };
  };

  planProgram =
    ext: counts: rules:
    (
      rulesOf:
      (
        reads:
        (planned: {
          inherit (planned) strata;
          specs = specsOf (b.concatMap (s: s.variants) planned.strata);
          errors = b.concatMap (s: s.errors) planned.strata;
        })
          (
            b.foldl' (planStep (context ext counts counts) reads rulesOf rules) {
              strata = [ ];
              leaders = { };
              leaderOf = { };
            } (wavesOf reads)
          )
      )
        (readsOf ext rulesOf)
    )
      (b.groupBy (r: b.head r.head) rules);

  # Rules without their negated relations, as join steps for a closure over `known`.
  # A negated external predicate stays: it decides on bound values, so it never depends on the model.
  planPositive =
    ext: known: rules:
    (
      cx:
      (variants: {
        inherit variants;
        groups = groupsOf cx (byRel variants) (byRel variants);
        specs = specsOf variants;
      })
        (map (r: planVariant cx null (r // { neg = b.filter cx.isExt r.neg; }) // { single = null; }) rules)
    )
      (context ext known { });
in
{
  inherit
    isVar
    planProgram
    planPositive
    ;
}
