# Stage 6: Unified error aggregation, dead-sink warnings, lazy Tupu Datalog `yen.invariants`,
# and complete cryptographic `seal` binding ALL `lib/` files and loaded modules.
self:
let
  b = builtins;
  h = self._core.helpers;
  d = self._core.datalog;
  dr = self._core.datalog_ref;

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
      ++
        (
          sinkSet:
          b.concatLists (
            h.mapAttrsToList (
              _: asp:
              b.concatMap (
                e:
                if b.isFunction e.value then
                  b.attrNames (b.intersectAttrs sinkSet (b.functionArgs e.value))
                else
                  [ ]
              ) asp.sinks
              ++ b.concatMap (
                cy:
                if b.isFunction cy.fn then b.attrNames (b.intersectAttrs sinkSet (b.functionArgs cy.fn)) else [ ]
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
                      b.attrNames (b.intersectAttrs sinkSet (b.functionArgs rd.${k}))
                    else
                      [ ]
                  ) (h.names rd)
                ) (kit.roles or { })
              )
            ) decl.kits
          )
          ++ (
            if decl.flake != null && b.isFunction decl.flake then
              b.attrNames (b.intersectAttrs sinkSet (b.functionArgs decl.flake))
            else
              [ ]
          )
        )
          (h.keySet decl.allSinkNames)
    );

  deadSinkWarnings =
    decl: routed:
    (
      readerSet:
      b.concatMap (
        sn:
        (
          receivers:
          h.optional (receivers != [ ] && !(readerSet ? ${sn})) {
            code = "dead-sink";
            sink = sn;
            inherit receivers;
            warning = "sink `${sn}` received elements at ${toString (b.length receivers)} receiver(s) but has no reader or `into` forward";
          }
        )
          (h.names (routed.memo.${sn} or { }))
      ) decl.allSinkNames
    )
      (h.keySet (readSinksOf decl));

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
    nodeRows:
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
      (b.mapAttrs (_: map (a: b.elemAt a 1)) (b.groupBy (a: "${b.elemAt a 2}:${b.elemAt a 3}") nodeRows));

  # Check questions take literals built from refs; an instance stands for its one scope.
  questions =
    solved: nodeRows: invs:
    (resolve: {
      why = l: dr.ask resolve "check.why" l (d.why solved.rules solved.model);
      whyNot = l: dr.ask resolve "check.whyNot" l (d.whyNot solved.rules solved.model);
      proof = l: dr.ask resolve "check.proof" l (d.proof solved.rules solved.model solved.certificate);
      judge =
        p: n: dr.ask resolve "check.judge" p (pa: dr.ask resolve "check.judge" n (d.judge solved.model pa));
      bad = badLiterals invs;
    })
      (scopeResolver nodeRows);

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
    h.keySet (
      b.concatMap (
        a:
        h.optional (
          b.length a >= 2
          && (b.head a == "val" || b.head a == "ref" || b.head a == "hasField")
          && b.isString (b.elemAt a 1)
        ) (b.elemAt a 1)
      ) (b.concatMap (rule: rule.pos ++ rule.neg) rules)
    );

  # Everything a rule may read after routing: `edb` per relation for the solver, and `facts` as one list.
  factsOf =
    tree: act: routed: allErrors:
    (edge: error: {
      facts = tree.edbFacts ++ act.model.hasFacts ++ act.model.relFacts ++ edge ++ error;
      edb = act.model.edb // {
        inherit edge error;
      };
    })
      (map (e: [
        "edge"
        e.sink
        e.from
        e.to
      ]) routed.edges)
      (
        map (
          e:
          d.atom [
            "error"
            (e.code or "error")
            (e.from or "<unknown>")
          ]
        ) allErrors
      );

  violationOf =
    messages: a:
    (
      name:
      {
        invariant = name;
        at = if b.length a == 3 then b.elemAt a 2 else h.drop 2 a;
        atom = a;
      }
      // (if messages.${name} or null == null then { } else { message = messages.${name}; })
    )
      (b.elemAt a 1);

  runInvariants =
    loaded: decl: known: act: opaqueFields: allErrors:
    if decl.invariants == { } then
      questions (d.solve { inherit (known) edb facts; } [ ]) known.edb.nodeOf { }
      // {
        ok = true;
        violations = [ ];
        incomplete = [ ];
        opaque = [ ];
        certified = true;
        certificate = null;
        lean = d.leanVerdict { } [ ] known.facts;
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
        invErrors = [ ];
      }
    else
      (
        compiled:
        (
          shapeErrors: messages:
          (
            solved: opaque:
            (
              violations: incomplete: certified:
              (
                ok:
                questions solved known.edb.nodeOf decl.invariants
                // {
                  inherit
                    ok
                    violations
                    incomplete
                    opaque
                    certified
                    ;
                  inherit (solved) certificate;
                  lean = d.leanVerdict { } compiled.rules known.facts;
                  seal = {
                    binding = {
                      engine = self._meta.engineHash;
                      modules = loaded.modulesHash;
                    };
                    ok = ok && allErrors == [ ] && act.undefined == [ ];
                    inherit
                      violations
                      incomplete
                      opaque
                      certified
                      ;
                  };
                  invErrors = shapeErrors ++ solved.errors;
                }
              )
                (
                  violations == [ ]
                  && incomplete == [ ]
                  && opaque == [ ]
                  && shapeErrors == [ ]
                  && solved.errors == [ ]
                )
            )
              (map (violationOf messages) (solved.db.bad.rows or [ ]))
              (map (violationOf messages) (b.filter (a: b.head a == "bad") solved.model.undefined))
              (d.verifyCertificate solved.rules solved.certificate)
          )
            (d.solve { inherit (known) edb facts; } compiled.rules)
            (
              (fields: if fields == { } then [ ] else b.filter (op: fields ? ${op.field}) opaqueFields) (
                referencedFieldsIn compiled.rules
              )
            )
        )
          (invShapeErrors decl.invariants ++ compiled.errors)
          (invMessagesOf decl.invariants)
      )
        (compileInvariants decl.invariants);

  checkAll =
    loaded: decl: tree: act: routed:
    (
      baseErrors:
      (invRes: {
        errors = baseErrors ++ invRes.invErrors;
        warnings = deadSinkWarnings decl routed;
        check = b.removeAttrs invRes [ "invErrors" ];
      })
        (runInvariants loaded decl (factsOf tree act routed baseErrors) act tree.opaqueFields baseErrors)
    )
      (
        loaded.loadErrors ++ decl.declErrors ++ tree.treeErrors ++ act.activateErrors ++ routed.routeErrors
      );
in
{
  inherit factsOf checkAll;
}
