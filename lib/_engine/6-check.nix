# Stage 6: Unified error aggregation, dead-sink warnings, lazy Tupu Datalog `yen.invariants`,
# and complete cryptographic `seal` binding ALL `lib/` files and loaded modules.
self:
let
  b = builtins;
  h = self._core.helpers;
  d = self._core.datalog;
  dr = self._core.datalog_ref;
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

  invMessageOf =
    fn:
    if !b.isFunction fn then
      null
    else
      (body: if b.isAttrs body && b.isString (body.message or null) then body.message else null) (
        fn (b.mapAttrs (x: _: d.mkVar x) (b.functionArgs fn))
      );

  invMessagesOf =
    invs: b.mapAttrs (_: vDecl: h.first (m: m != null) (map invMessageOf (h.toList vDecl))) invs;

  # ── Compile `yen.invariants` through the one by-reference rule compiler; the head is the `bad` row ──
  compileInvariants =
    invs:
    (compiled: {
      rules = map (x: x.rule) (b.filter (x: x.errors == [ ]) compiled);
      errors = b.concatMap (x: x.errors) compiled;
    })
      (
        b.concatLists (
          h.mapAttrsToList (
            n: vDecl:
            map (dr.ruleWith null (
              body:
              if body ? bad then
                {
                  atom = [
                    "bad"
                    n
                  ]
                  ++ h.toList body.bad;
                }
              else
                body.head or null
            ) "invariant:${n}") (b.filter b.isFunction (h.toList vDecl))
          ) invs
        )
      );

  # A check question names an instance; inside the fleet it stands for its one scope.
  scopeResolver =
    facts:
    (
      idx: kind: name:
      (
        ids:
        if b.length ids == 1 then
          {
            term = b.head ids;
            errors = [ ];
          }
        else
          {
            errors = [
              (h.errWith "check:${kind}.${name}"
                "instance `${kind}.${name}` has ${toString (b.length ids)} scopes; a check question needs exactly one"
                {
                  code = "not-one-scope";
                  fix = "ask about one scope record, or an instance with one scope";
                }
              )
            ];
          }
      )
        (idx."${kind}:${name}" or [ ])
    )
      (
        b.mapAttrs (_: map (a: b.elemAt a 1)) (
          b.groupBy (a: "${b.elemAt a 2}:${b.elemAt a 3}") (
            b.filter (a: b.length a == 4 && b.head a == "nodeOf") facts
          )
        )
      );

  # Check questions take literals built from refs; an instance stands for its one scope.
  questions =
    solved: facts: invs:
    (resolve: {
      why = l: dr.ask resolve "check.why" l (d.why solved.rules solved.model);
      whyNot = l: dr.ask resolve "check.whyNot" l (d.whyNot solved.rules solved.model);
      proof = l: dr.ask resolve "check.proof" l (d.proof solved.rules solved.model solved.certificate);
      judge =
        p: n: dr.ask resolve "check.judge" p (pa: dr.ask resolve "check.judge" n (d.judge solved.model pa));
      bad = badLiterals invs;
    })
      (scopeResolver facts);

  # `result.check.bad.<invariant> scope` is the violation row as a literal (an instance joins to its scope).
  badLiterals =
    invs:
    b.mapAttrs (
      n: _: s:
      if h.isInstRef s then
        {
          atom = [
            "bad"
            n
            { var = "#b"; }
          ];
          join = [
            [
              "nodeOf"
              { var = "#b"; }
              (h.renderKind s.__inst.kind)
              s.__inst.name
            ]
          ];
        }
      else
        {
          atom = [
            "bad"
            n
            s
          ];
        }
    ) invs;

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

  allFactsOf =
    decl: tree: act: routed: allErrors:
    tree.edbFacts
    ++ act.memberFacts
    ++ act.hasFacts
    ++ b.concatLists (
      h.mapAttrsToList (relName: _: act.solved.db."rel:${relName}".rows or [ ]) decl.relations
    )
    ++ map (e: [
      "edge"
      e.sink
      e.from
      e.to
    ]) routed.edges
    ++ map (e: [
      "error"
      (e.code or "error")
      (e.from or "<unknown>")
    ]) allErrors;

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
        lean = d.leanVerdict { } [ ] (allFactsOf decl tree act routed allErrors);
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
      }
      // questions (d.solveProgram { } [ ] (allFactsOf decl tree act routed allErrors)) (allFactsOf decl
        tree
        act
        routed
        allErrors
      ) { }
      // {
        invErrors = [ ];
      }
    else
      (
        invC: invMsgs:
        (
          shapeErrs:
          (
            invRules:
            (
              refFields:
              (
                opaqueHits:
                (
                  allFacts:
                  (
                    solved:
                    (
                      violations: incomplete: certified:
                      (
                        verdictOk:
                        questions solved allFacts decl.invariants
                        // {
                          ok = verdictOk;
                          inherit
                            violations
                            incomplete
                            certified
                            ;
                          opaque = opaqueHits;
                          inherit (solved) certificate;
                          lean = d.leanVerdict { } invRules allFacts;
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
                          invErrors = shapeErrs ++ solved.errors;
                        }
                      )
                        (
                          violations == [ ]
                          && incomplete == [ ]
                          && opaqueHits == [ ]
                          && shapeErrs == [ ]
                          && solved.errors == [ ]
                        )
                    )
                      (map (
                        a:
                        (
                          invName: msg:
                          {
                            invariant = invName;
                            at = if b.length a == 3 then b.elemAt a 2 else h.drop 2 a;
                            atom = a;
                          }
                          // (if msg != null then { message = msg; } else { })
                        )
                          (b.elemAt a 1)
                          (invMsgs.${b.elemAt a 1} or null)
                      ) (b.filter (a: b.head a == "bad") solved.model.true))
                      (map (
                        a:
                        (
                          invName: msg:
                          {
                            invariant = invName;
                            at = if b.length a == 3 then b.elemAt a 2 else h.drop 2 a;
                            atom = a;
                          }
                          // (if msg != null then { message = msg; } else { })
                        )
                          (b.elemAt a 1)
                          (invMsgs.${b.elemAt a 1} or null)
                      ) (b.filter (a: b.head a == "bad") solved.model.undefined))
                      (d.verifyCertificate solved.rules solved.certificate)
                  )
                    (d.solveProgram { } invRules allFacts)
                )
                  (allFactsOf decl tree act routed allErrors)
              )
                (b.filter (op: b.elem op.field refFields) tree.opaqueFields)
            )
              (referencedFieldsIn invRules)
          )
            invC.rules
        )
          (invShapeErrors decl.invariants ++ invC.errors)
      )
        (compileInvariants decl.invariants)
        (invMessagesOf decl.invariants);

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
