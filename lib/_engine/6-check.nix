# Stage 6: Unified error aggregation, dead-sink warnings, lazy Tupu Datalog `yen.invariants`,
# and complete cryptographic `seal` binding ALL `lib/` files and loaded modules.
self:
let
  b = builtins;
  h = self._core.helpers;
  d = self._core.datalog;
  d2 = self._engine."2-declare";

  # ── Dead-sink diagnostics (`warnings`): sinks with >= 1 emitter and 0 readers/forwards/`out` consumers ──
  readSinksOf =
    decl:
    h.uniq (
      [ "out" ]
      ++ b.concatLists (
        h.mapAttrsToList (
          _: kd:
          b.concatLists (
            h.mapAttrsToList (
              sn: sDecl: h.optional ((sDecl.into or { }) != { } || (sDecl.intoParent or { }) != { }) sn
            ) kd.sinks
          )
        ) decl.kinds
      )
      ++ b.concatLists (
        h.mapAttrsToList (
          _: asp:
          b.concatMap (
            e:
            if b.isFunction e.value then
              b.filter (k: b.elem k decl.allSinkNames) (b.attrNames (b.functionArgs e.value))
            else
              [ ]
          ) asp.sinks
          ++ b.concatMap (
            cy:
            if b.isFunction cy.fn then
              b.filter (k: b.elem k decl.allSinkNames) (b.attrNames (b.functionArgs cy.fn))
            else
              [ ]
          ) asp.cycles
        ) decl.aspects
      )
      ++ b.concatLists (
        h.mapAttrsToList (
          _: kit:
          b.concatLists (
            h.mapAttrsToList (
              _: rd:
              b.concatMap (
                k:
                if b.isFunction rd.${k} then
                  b.filter (a: b.elem a decl.allSinkNames) (b.attrNames (b.functionArgs rd.${k}))
                else
                  [ ]
              ) (h.names rd)
            ) (kit.roles or { })
          )
        ) decl.kits
      )
      ++ (
        if decl.flake != null && b.isFunction decl.flake then
          b.filter (k: b.elem k decl.allSinkNames) (b.attrNames (b.functionArgs decl.flake))
        else
          [ ]
      )
    );

  deadSinkWarnings =
    decl: routed:
    (
      readers:
      b.concatMap (
        sn:
        (
          receivers:
          h.optional (receivers != [ ] && !(b.elem sn readers)) {
            code = "dead-sink";
            sink = sn;
            inherit receivers;
            warning = "sink `${sn}` received elements at ${toString (b.length receivers)} receiver(s) but has no reader or `into` forward";
          }
        )
          (h.names (routed.memo.${sn} or { }))
      ) decl.allSinkNames
    )
      (readSinksOf decl);

  # ── Compile `yen.invariants` into Tupu Datalog rules ──
  ownVar =
    i: term:
    if b.isAttrs term && term ? var && h.hasPrefix "#" term.var then
      { var = "${term.var}${toString i}"; }
    else
      term;

  expandLit =
    i: l:
    if b.isAttrs l && l ? atom then
      {
        atom = map (ownVar i) l.atom;
        join = map (map (ownVar i)) (l.join or [ ]);
      }
    else
      {
        atom = l;
        join = [ ];
      };

  compileInvRule =
    invName: ruleFn:
    (
      body:
      (posLits: negLits: {
        head =
          if body ? bad then
            [
              "bad"
              invName
            ]
            ++ h.toList body.bad
          else
            d.atom body.head;
        pos =
          map (x: x.atom) posLits
          ++ map d.atom (body.when or [ ])
          ++ b.concatMap (x: x.join) (posLits ++ negLits);
        neg = map (x: x.atom) negLits;
        aggs = body.aggs or [ ];
      })
        (b.genList (i: expandLit i (b.elemAt (body.pos or [ ]) i)) (b.length (body.pos or [ ])))
        (b.genList (i: expandLit (i + 1000) (b.elemAt (body.neg or [ ]) i)) (b.length (body.neg or [ ])))
    )
      (ruleFn (b.mapAttrs (x: _: d.mkVar x) (b.functionArgs ruleFn)));

  invShapeErrors =
    invs:
    b.concatLists (
      h.mapAttrsToList (
        n: vDecl:
        (
          fns:
          h.optional (fns == [ ] || !b.all b.isFunction fns) (
            h.errWith "invariant:${n}"
              "invariant `${n}` must be a rule function `{ H, ... }: { bad = H; pos = [ ... ]; }` or list of them"
              {
                code = "invariant-data";
                path = [
                  "invariants"
                  n
                ];
                fix = "write `yen.invariants.${n} = { H, ... }: { bad = H; pos = [ ... ]; };`";
              }
          )
        )
          (h.toList vDecl)
      ) invs
    );

  # Fields explicitly queried by invariant rules (for sound lazy `opaque` checks!)
  referencedFieldsIn =
    rules:
    h.uniq (
      b.concatMap (
        r:
        b.concatMap (
          a:
          if
            b.length a >= 2
            && (b.head a == "val" || b.head a == "ref" || b.head a == "hasField")
            && b.isString (b.elemAt a 1)
          then
            [ (b.elemAt a 1) ]
          else
            [ ]
        ) ((r.pos or [ ]) ++ (r.neg or [ ]))
      ) rules
    );

  runInvariants =
    loaded: decl: tree: act: routed: allErrors:
    if decl.invariants == { } then
      {
        ok = true;
        violations = [ ];
        incomplete = [ ];
        opaque = [ ];
        certified = true;
        certificate = null;
        seal = {
          binding = {
            engine = self._meta.engineHash;
            modules = loaded.modulesHash;
          };
          ok = allErrors == [ ] && act.undefined == [ ];
          violations = [ ];
          incomplete = [ ];
          opaque = [ ];
          certified = true;
        };
        why = _: [ ];
        whyNot = _: [ ];
        proof = _: null;
        judge = _: _: "neither";
        invErrors = [ ];
      }
    else
      (
        shapeErrs:
        (
          invRules:
          (
            refFields:
            (
              opaqueHits:
              (
                edgeFacts: errFacts: baseFacts:
                (
                  solved:
                  (
                    violations: incomplete: certified:
                    (verdictOk: {
                      ok = verdictOk;
                      inherit
                        violations
                        incomplete
                        certified
                        ;
                      opaque = opaqueHits;
                      inherit (solved) certificate;
                      seal = {
                        binding = {
                          engine = self._meta.engineHash;
                          modules = loaded.modulesHash;
                        };
                        ok = verdictOk && allErrors == [ ] && act.undefined == [ ];
                        inherit
                          violations
                          incomplete
                          certified
                          ;
                        opaque = opaqueHits;
                      };
                      why = litArg: d.why solved.rules solved.model litArg;
                      whyNot = litArg: d.whyNot solved.rules solved.model litArg;
                      proof = litArg: d.proof solved.rules solved.model solved.certificate litArg;
                      judge = pArg: nArg: d.judge solved.model pArg nArg;
                      invErrors = shapeErrs ++ solved.errors;
                    })
                      (
                        violations == [ ]
                        && incomplete == [ ]
                        && opaqueHits == [ ]
                        && shapeErrs == [ ]
                        && solved.errors == [ ]
                      )
                  )
                    (map (a: {
                      invariant = b.elemAt a 1;
                      at = if b.length a == 3 then b.elemAt a 2 else h.drop 2 a;
                      atom = a;
                    }) (b.filter (a: b.head a == "bad") solved.model.true))
                    (map (a: {
                      invariant = b.elemAt a 1;
                      at = if b.length a == 3 then b.elemAt a 2 else h.drop 2 a;
                      atom = a;
                    }) (b.filter (a: b.head a == "bad") solved.model.undefined))
                    (d.verifyCertificate solved.rules solved.certificate)
                )
                  (d.solveProgram { } invRules (baseFacts ++ edgeFacts ++ errFacts))
              )
                (map (e: [
                  "edge"
                  e.sink
                  e.from
                  e.to
                ]) routed.edges)
                (map (e: [
                  "error"
                  (e.code or "error")
                  (e.from or "<unknown>")
                ]) allErrors)
                (
                  tree.edbFacts
                  ++ act.memberFacts
                  ++ (act.solved.db.has.rows or [ ])
                  ++ b.concatLists (
                    h.mapAttrsToList (relName: _: act.solved.db."rel:${relName}".rows or [ ]) decl.relations
                  )
                )
            )
              (b.filter (op: b.elem op.field refFields) tree.opaqueFields)
          )
            (referencedFieldsIn invRules)
        )
          (
            b.concatLists (
              h.mapAttrsToList (
                n: vDecl: map (compileInvRule n) (b.filter b.isFunction (h.toList vDecl))
              ) decl.invariants
            )
          )
      )
        (invShapeErrors decl.invariants);

  checkAll =
    loaded: decl: tree: act: routed:
    (
      baseErrors:
      (invRes: {
        errors = baseErrors ++ invRes.invErrors;
        warnings = deadSinkWarnings decl routed;
        check = b.removeAttrs invRes [ "invErrors" ];
      })
        (runInvariants loaded decl tree act routed baseErrors)
    )
      (
        loaded.loadErrors ++ decl.declErrors ++ tree.treeErrors ++ act.activateErrors ++ routed.routeErrors
      );
in
{
  inherit checkAll;
}
