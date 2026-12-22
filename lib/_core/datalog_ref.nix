# Datalog by reference. Rules are `{ X, ... }:` functions; facts and questions are literals built from refs
# (`yen.relations.<r> term…`, `yen.facts…`). A hand-written list such as `[ "serves" "web-1" ]` is refused
# with `not-a-literal`, so no relation or instance is ever named by a string.
self:
let
  b = builtins;
  h = self._core.helpers;
  d = self._core.datalog;
  inherit (self._core.datalog_plan) isVar;

  imap = f: xs: b.genList (i: f i (b.elemAt xs i)) (b.length xs);
  isLit = x: b.isAttrs x && b.isList (x.atom or null);

  notLit =
    from:
    h.errWith from
      "a Datalog literal must be built from refs (`yen.relations.<r> term…` or `yen.facts…`), not a hand-written list"
      {
        code = "not-a-literal";
        fix = "write `yen.relations.<relation> term…` or `yen.facts.<kind>.<field> scope value`";
      };
  notGround =
    from:
    h.errWith from "a fact or a question must be ground: every term a ref or a value, no variable" {
      code = "not-ground";
      fix = "replace each variable with an instance, a scope, or a value";
    };
  notRule =
    from:
    h.errWith from "a Datalog rule must be a function `{ X, ... }: { head = …; pos = [ … ]; }`" {
      code = "not-a-rule";
      fix = "write the rule as `{ X, ... }: { head = yen.relations.<r> X; pos = [ … ]; }` or with `sql`";
    };

  # `nodeOf var kind name` joins come from instance arguments (`yen.relations.r yen.host.a`).
  isInstJoin =
    j:
    b.length j == 4
    && b.head j == "nodeOf"
    && isVar (b.elemAt j 1)
    && b.isString (b.elemAt j 2)
    && b.isString (b.elemAt j 3);

  # Engine-made `#` variables are renamed per literal, so two literals never share one.
  own = i: t: if isVar t && h.hasPrefix "#" t.var then { var = "${t.var}${toString i}"; } else t;

  bindInst =
    resolve: acc: j:
    (r: {
      terms = acc.terms // (if r ? term then { ${(b.elemAt j 1).var} = r.term; } else { });
      errors = acc.errors ++ r.errors;
    })
      (resolve (b.elemAt j 2) (b.elemAt j 3));

  # resolve :: kind -> name -> { term?; errors; } maps an instance to the term the facts use.
  # resolve = null keeps the instance join for the fleet solver, which reads `nodeOf` facts.
  groundWith =
    resolve: from: i: l:
    if !isLit l then
      {
        atom = [ ];
        extra = [ ];
        errors = [ (notLit from) ];
      }
    else
      (env: {
        atom = map (t: if isVar t && env.terms ? ${t.var} then env.terms.${t.var} else own i t) (d.atom l);
        extra = map (j: map (own i) (d.atom j)) (
          b.filter (j: resolve == null || !isInstJoin j) (l.join or [ ])
        );
        inherit (env) errors;
      })
        (
          b.foldl' (bindInst resolve) {
            terms = { };
            errors = [ ];
          } (if resolve == null then [ ] else b.filter isInstJoin (l.join or [ ]))
        );

  # Outside a fleet an instance stands for itself: `{ kind; name; }`.
  byIdentity = kind: name: {
    term = { inherit kind name; };
    errors = [ ];
  };

  question =
    resolve: from: l:
    (
      q:
      q
      // {
        errors =
          q.errors ++ h.optional (q.errors == [ ] && (q.extra != [ ] || b.any isVar q.atom)) (notGround from);
      }
    )
      (groundWith resolve from 0 l);

  ask =
    resolve: from: l: k:
    (q: if q.errors == [ ] then k q.atom else b.head q.errors) (question resolve from l);

  # `when` takes only comparisons built from variables (`A.neq B`, `R.lt 2`).
  comparisons = b.removeAttrs (d.mkVar "_") [ "var" ];
  whenOf =
    from: w:
    if b.isList w && w != [ ] && b.isString (b.head w) && comparisons ? ${b.head w} then
      {
        atom = d.atom w;
        errors = [ ];
      }
    else
      {
        atom = [ ];
        errors = [ (notLit from) ];
      };

  aggOf =
    resolve: from: i: a:
    (pos: neg: {
      agg = a // {
        pos = map (x: x.atom) pos ++ b.concatMap (x: x.extra) (pos ++ neg);
        neg = map (x: x.atom) neg;
        expr = if a.expr or null == null then null else d.term a.expr;
      };
      errors = b.concatMap (x: x.errors) (pos ++ neg);
    })
      (imap (j: groundWith resolve from "a${toString i}p${toString j}") (a.pos or [ ]))
      (imap (j: groundWith resolve from "a${toString i}n${toString j}") (a.neg or [ ]));

  # One compiler for every rule: `yen.relations`, `yen.invariants`, `at.rule`, `res.query`, and `yen.datalog`.
  # headOf picks the head literal from the body (`head`, the `bad` row of an invariant, or the `at.rule` scope).
  ruleWithEnv =
    env: resolve: headOf: from: fn:
    if !b.isFunction fn then
      {
        rule = null;
        errors = [ (notRule from) ];
      }
    else
      (
        body:
        (head: pos: neg: whens: aggs: {
          rule = {
            head = head.atom;
            pos =
              map (x: x.atom) pos ++ map (x: x.atom) whens ++ b.concatMap (x: x.extra) ([ head ] ++ pos ++ neg);
            neg = map (x: x.atom) neg;
            aggs = map (x: x.agg) aggs;
          };
          errors = b.concatMap (x: x.errors) ([ head ] ++ pos ++ neg ++ whens ++ aggs);
        })
          (groundWith resolve from "h" (headOf body))
          (imap (i: groundWith resolve from "p${toString i}") (body.pos or [ ]))
          (imap (i: groundWith resolve from "n${toString i}") (body.neg or [ ]))
          (map (whenOf from) (body.when or [ ]))
          (imap (aggOf resolve from) (body.aggs or [ ]))
      )
        (fn (b.mapAttrs (x: _: env.${x} or (d.mkVar x)) (b.functionArgs fn)));

  ruleWith = ruleWithEnv { };

  ruleOf = ruleWith byIdentity (body: body.head or null);

  okOnly = f: xs: map f (b.filter (x: x.errors == [ ]) xs);

  solveProgramWith =
    opts: rules: facts:
    (
      rs: fs:
      (
        s:
        s
        // {
          errors = b.concatMap (x: x.errors) (rs ++ fs) ++ s.errors;
          model = s.model // {
            holds = l: (q: q.errors == [ ] && s.model.holds q.atom) (question byIdentity "holds" l);
          };
        }
      )
        (
          d.solveProgramWith { budget = opts.budget or 100000; } (okOnly (x: x.rule) rs) (
            okOnly (x: x.atom) fs
          )
        )
    )
      (imap (i: ruleOf "rule:${toString i}") rules)
      (imap (i: question byIdentity "fact:${toString i}") facts);
in
{
  inherit
    solveProgramWith
    ask
    ruleWith
    ruleWithEnv
    ;
  solveProgram = solveProgramWith { };
  why =
    rules: model: l:
    ask byIdentity "why" l (d.why rules model);
  whyNot =
    rules: model: l:
    ask byIdentity "whyNot" l (d.whyNot rules model);
  proof =
    rules: model: cert: l:
    ask byIdentity "proof" l (d.proof rules model cert);
  judge =
    model: p: n:
    ask byIdentity "judge" p (
      pa: ask byIdentity "judge" n (d.judge (model // { holds = a: b.elem a model.true; }) pa)
    );
}
