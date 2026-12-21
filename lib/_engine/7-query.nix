# Stage 7: Canonical `result` projection, recursive `jsonSafe` secret redaction,
# `targets.<kind>.<name>.module`, `impact`, `ask`, and fail-closed `out`/`flake`.
self:
let
  b = builtins;
  h = self._core.helpers;
  t = self._core.types;
  g = self._core.graphs;
  d = self._core.datalog;
  dp = self._core.datalog_plan;
  dr = self._core.datalog_ref;
  c6 = self._engine."6-check";
  d2 = self._engine."2-declare";

  # Recursively redact ALL secret fields on a scope AND its `parent`/`up`/`rup`!
  redactScopeChain =
    decl: scObj:
    (
      kd:
      (
        redactedData:
        t.jsonSafe redactedData
        // {
          inherit (scObj) __scope;
          inherit (scObj) _key;
          inherit (scObj) id;
          inherit (scObj) kind;
          inherit (scObj) name;
          inherit (scObj) depth;
          parent = if scObj.parent == null then null else redactScopeChain decl scObj.parent;
          up = map (anc: anc.id) scObj.up;
          rup = map (anc: anc.id) scObj.rup;
          ref =
            if scObj.__instRef ? __inst then
              {
                inherit (scObj.__instRef.__inst) kind name;
              }
            else
              {
                inherit (scObj) kind name;
              };
        }
      )
        (if kd != null then t.redactTree kd.fields scObj.data else scObj.data)
    )
      (decl.kinds.${scObj.kindKey} or null);

  redactedInventory =
    decl: tree:
    b.mapAttrs (
      tk: instMap:
      (kd: b.mapAttrs (_: data: if kd != null then t.redactTree kd.fields data else data) instMap) (
        decl.kinds.${tk} or null
      )
    ) tree.instData;

  modSinkList =
    sinkVals:
    b.concatLists (
      map (sn: if b.isList (sinkVals.${sn} or null) then sinkVals.${sn} else [ ]) [
        "nixos"
        "darwin"
        "hm"
        "home"
        "wsl"
        "droid"
      ]
    );

  # Build `targets.<kind>.<name>.module` for incremental adoption / Clan / VM test reuse!
  buildTargets =
    decl: tree: routed:
    b.mapAttrs (
      kKey: instScopes:
      b.mapAttrs (
        _: scList:
        (
          scObj:
          (
            kd:
            (sinkVals: {
              inherit (scObj) id;
              scopes = map (s: s.id) scList;
              sinks = sinkVals;
              module = {
                imports = modSinkList sinkVals;
              };
            })
              (h.genAttrs (h.names (kd.sinks or { })) (sn: (routed.memo.${sn}.${scObj.id}.value or null)))
          )
            (decl.kinds.${kKey} or { })
        )
          (b.head scList)
      ) instScopes
    ) tree.byInst;

  # Impact query: downstream scopes reached from `startScope` via sink edges!
  computeImpact =
    routed: start:
    (
      startId:
      (depG: {
        from = startId;
        reached = b.filter (x: x != startId) (g.reachFrom depG startId);
      })
        (
          g.fromEdges (
            map (e: {
              inherit (e) from to;
            }) routed.edges
          )
        )
    )
      (if h.isScope start then start.__scope.id else toString start);

  coerceParamVal =
    decl: tree: qName: path: ty: val:
    if ty.kindRef != null && b.isString val then
      (
        kKey:
        (
          candKinds:
          (
            foundKinds:
            if foundKinds != [ ] then
              {
                value = d2.mkInstRef decl.kinds.${b.head foundKinds}.path val;
                errors = [ ];
              }
            else
              (knownNames: {
                value = val;
                errors = [
                  (h.errWith "query:${qName}" "unknown `${kKey}` instance `${val}` for param `${h.renderKind path}`" {
                    code = "unknown-instance";
                    kind = kKey;
                    inherit path;
                    near = h.near val knownNames;
                    want = knownNames;
                    fix = "pass a declared `${kKey}` instance name or ref";
                  })
                ];
              })
                (b.concatMap (sk: h.names (tree.topInstances.${sk} or { })) candKinds)
          )
            (b.filter (sk: (tree.topInstances.${sk} or { }) ? ${val}) candKinds)
        )
          (decl.subtypes.${kKey} or [ kKey ])
      )
        (h.renderKind ty.kindRef.__kind)
    else if (ty.outerKind or null) == "listOf" && b.isList val then
      (items: {
        value = map (x: x.value) items;
        errors = b.concatMap (x: x.errors) items;
      })
        (
          b.genList (
            i: coerceParamVal decl tree qName (path ++ [ (toString i) ]) ty.elemType (b.elemAt val i)
          ) (b.length val)
        )
    else
      {
        value = val;
        errors = [ ];
      };

  decodeQueryParams =
    decl: tree: qName: schema: rawParams:
    if !h.isPlainAttrs rawParams then
      {
        value = { };
        errors = [
          (h.errWith "query:${qName}" "query `${qName}` params must be an attrset" {
            code = "type-mismatch";
            got = b.typeOf rawParams;
            fix = "pass an attribute set `{ ... }` to `result.ask.${qName}`";
          })
        ];
      }
    else
      (
        paramNames:
        (
          unknownErrs:
          b.foldl'
            (
              acc: k:
              (
                ty:
                if !(rawParams ? ${k}) then
                  if ty.hasDefault then
                    acc
                    // {
                      value = acc.value // {
                        ${k} = t.applyDefaults ty ty.default;
                      };
                    }
                  else
                    acc
                    // {
                      errors = acc.errors ++ [
                        (h.errWith "query:${qName}" "missing required param `${k}` for query `${qName}`" {
                          code = "missing-field";
                          path = [ k ];
                          want = ty.desc;
                          fix = "pass `${k}` to `result.ask.${qName}`";
                        })
                      ];
                    }
                else
                  (
                    coerced:
                    (val: {
                      value = acc.value // {
                        ${k} = val;
                      };
                      errors =
                        acc.errors
                        ++ coerced.errors
                        ++ (if coerced.errors == [ ] then t.checkWith decl.subtypes "query:${qName}" [ k ] ty val else [ ]);
                    })
                      (t.applyDefaults ty coerced.value)
                  )
                    (coerceParamVal decl tree qName [ k ] ty rawParams.${k})
              )
                (t.toType schema.${k})
            )
            {
              value = { };
              errors = unknownErrs;
            }
            paramNames
        )
          (
            map (
              k:
              h.errWith "query:${qName}" "unknown param `${k}` for query `${qName}`" {
                code = "unknown-field";
                path = [ k ];
                near = h.near k paramNames;
                want = paramNames;
                fix = "use one of the declared query params";
              }
            ) (b.filter (k: !(schema ? ${k})) (h.names rawParams))
          )
      )
        (h.names schema);

  # Ad-hoc pure-Nix Datalog query runner (works identically with `yen.sql` or raw Datalog rules, in config or `nix repl`).
  # Head / `select` may be a ref literal, a single variable, a list of terms, or a plain attrset record of terms.
  queryHeadSpec =
    body:
    (
      raw:
      if raw == null then
        {
          lit = null;
          pred = null;
          kind = "none";
          keys = [ ];
        }
      else if dp.isVar raw then
        {
          lit = {
            atom = [
              "__query"
              raw
            ];
            join = [ ];
          };
          pred = "__query";
          kind = "scalar";
          keys = [ ];
        }
      else if b.isList raw then
        {
          lit = {
            atom = [ "__query" ] ++ raw;
            join = [ ];
          };
          pred = "__query";
          kind = "tuple";
          keys = [ ];
        }
      else if b.isAttrs raw && b.isList (raw.atom or null) then
        {
          lit = raw;
          pred = b.head raw.atom;
          kind = "tuple";
          keys = [ ];
        }
      else if h.isPlainAttrs raw then
        (ks: {
          lit = {
            atom = [ "__query" ] ++ map (k: raw.${k}) ks;
            join = [ ];
          };
          pred = "__query";
          kind = "record";
          keys = ks;
        })
          (h.names raw)
      else
        {
          lit = raw;
          pred = null;
          kind = "raw";
          keys = [ ];
        }
    )
      (body.select or body.head or body.scope or body.bad or null);

  projectQueryRow =
    spec: row:
    if spec.kind == "scalar" then
      b.elemAt row 1
    else if spec.kind == "record" then
      b.listToAttrs (
        b.genList (i: {
          name = b.elemAt spec.keys i;
          value = b.elemAt row (i + 1);
        }) (b.length spec.keys)
      )
    else
      b.tail row;

  buildQuery =
    refEnv: decl: tree: act: routed: allErrors:
    (
      facts: q:
      (
        fns:
        if fns == [ ] then
          {
            ok = false;
            rows = [ ];
            errors = [
              (h.errWith "query" "expected a Datalog rule function or list of rule functions" {
                code = "not-a-rule";
                fix = "pass `{ ... }: yen.sql { select = ...; from = [ ... ]; }` or a Datalog rule `{ ... }: { head = ...; pos = [ ... ]; }`";
              })
            ];
          }
        else
          (
            compiled:
            (
              errs:
              if errs != [ ] then
                {
                  ok = false;
                  rows = [ ];
                  errors = errs;
                }
              else
                (
                  lastFn:
                  (
                    spec:
                    (
                      solved:
                      if solved.errors != [ ] then
                        {
                          ok = false;
                          rows = [ ];
                          inherit (solved) errors;
                        }
                      else
                        {
                          ok = true;
                          rows = map (projectQueryRow spec) (solved.db.${spec.pred}.rows or [ ]);
                          errors = [ ];
                        }
                    )
                      (d.solveProgram { } (map (x: x.rule) compiled) facts)
                  )
                    (
                      queryHeadSpec (
                        lastFn (b.mapAttrs (x: _: if x == "yen" then refEnv else d.mkVar x) (b.functionArgs lastFn))
                      )
                    )
                )
                  (b.elemAt fns (b.length fns - 1))
            )
              (b.concatMap (x: x.errors) compiled)
          )
            (
              b.genList (
                i:
                dr.ruleWithEnv { yen = refEnv; } null (body: (queryHeadSpec body).lit) "query:${toString i}" (
                  b.elemAt fns i
                )
              ) (b.length fns)
            )
      )
        (
          if b.isList q then
            q
          else if b.isFunction q then
            [ q ]
          else
            [ ]
        )
    )
      (c6.allFactsOf decl tree act routed allErrors);

  # Stored `yen.queries.<name>` callable via `result.ask.<name> params`
  buildAsk =
    decl: tree: result:
    b.mapAttrs (
      qName: qDecl:
      if b.isFunction qDecl then
        params: qDecl (params // { inherit result; })
      else if b.isAttrs qDecl && b.isFunction (qDecl.answer or null) then
        if !(qDecl ? params) || qDecl.params == { } then
          params: qDecl.answer (params // { inherit result; })
        else
          rawParams:
          (
            decoded:
            if decoded.errors != [ ] then
              {
                ok = false;
                inherit (decoded) errors;
              }
            else
              qDecl.answer (decoded.value // { inherit result; })
          )
            (decodeQueryParams decl tree qName qDecl.params rawParams)
      else
        _:
        h.errWith "query:${qName}" "query `${qName}` must provide an `answer` function" {
          code = "bad-query";
          fix = "write `yen.queries.${qName}.answer = { result, ... }: ...;`";
        }
    ) decl.queries;

  # Schema summary (JSON-safe)
  buildSchema = decl: {
    kinds = b.mapAttrs (_: kd: {
      inherit (kd)
        path
        supers
        childKinds
        ;
      hasBoundary = kd.intercept != [ ];
      fields = b.mapAttrs (_: f: if t.isType f then (t.toType f).name else "group") kd.fields;
      sinks = h.names kd.sinks;
    }) decl.kinds;
    aspects = h.names decl.aspects;
    kits = b.mapAttrs (_: kd: h.names (kd.roles or { })) decl.kits;
    assemblies = b.mapAttrs (_: a: {
      inherit (a) kit;
      roles = h.names a.roles;
    }) decl.assemblies;
  };

  # Label trust map (`yen.labels."agent/" = { trust = 1; }`)
  unlabeled = {
    trust = 0;
    prefix = null;
    file = null;
  };

  labelForOrigins =
    labelTable: origins:
    b.foldl' (acc: x: if acc == null || (x.trust or 0) < (acc.trust or 0) then x else acc) null (
      b.concatMap (
        f:
        map (
          p:
          labelTable.${p}
          // {
            prefix = p;
            file = f;
          }
        ) (b.filter (p: h.hasInfix "/${p}" f || h.hasPrefix p f) (h.names labelTable))
      ) origins
    );

  buildLabels =
    decl:
    if decl.labels == { } then
      { }
    else
      b.mapAttrs (
        _: asp: (lbl: if lbl == null then unlabeled else lbl) (labelForOrigins decl.labels asp.origins)
      ) decl.aspects;

  finalize =
    refEnv: loaded: decl: tree: act: routed: checked:
    h.fix (
      result:
      (isOk: rawOut: failPayload: {
        ok = isOk;
        inherit (checked) errors warnings check;
        inherit (act)
          undefined
          active
          settings
          explain
          ;
        inherit (routed) reduced;
        out = if isOk then rawOut else failPayload;
        flake = {
          yen = b.removeAttrs result [ "flake" ];
        }
        // (
          if !isOk then
            failPayload
          else if decl.flake != null then
            if b.isFunction decl.flake then decl.flake (routed.rootSources // { out = rawOut; }) else decl.flake
          else
            rawOut
        );
        scopes = map (redactScopeChain decl) (tree.scopes ++ act.members);
        inventory = redactedInventory decl tree;
        schema = buildSchema decl;
        graph = {
          edges = map (e: b.removeAttrs e [ "aspectRef" ]) routed.edges;
        };
        impact = computeImpact routed;
        inherit (decl) declaredIn;
        labels = buildLabels decl;
        targets = buildTargets decl tree routed;
        inherit (decl) queries;
        ask = buildAsk decl tree result;
        query = buildQuery refEnv decl tree act routed checked.errors;
        facts = tree.edbFacts ++ act.memberFacts;
        meta = {
          engineHash = self._meta.engineHash;
          inherit (loaded) modulesHash;
          moduleCount = b.length loaded.modules;
        };
      })
        (checked.errors == [ ] && act.undefined == [ ] && checked.check.ok && checked.check.opaque == [ ])
        (routed.memo.out.root.value or { })
        {
          invalid-flake-errors = {
            inherit (checked) errors;
            inherit (act) undefined;
            inherit (checked.check)
              violations
              incomplete
              opaque
              ;
          };
        }
    );
in
{
  inherit finalize;
}
