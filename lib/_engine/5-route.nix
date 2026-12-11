# Stage 5: Unified Cycle.js Reactive Fixpoint Engine (`sources -> sinks`).
# - Declarative aspects, `cycle` components, and kit roles all run through ONE reactive pipeline.
# - Tree Driver (`tree.select` / `tree.*` queries, zero `throw`).
# - Kind boundary interceptors (`wall` / `passUp` / `intercept`) and aspect `wrap` middleware.
# - Structural deduplication (`aspectKey, fileIdx, multiIdx, fromScopeId, toScopeId`) — zero `isFunction` hack.
# - Collision-free partial arg filling (`__functor` + `__functionArgs`) compatible with `nixpkgs.lib.evalModules`.
self:
let
  b = builtins;
  h = self._core.helpers;
  t = self._core.types;
  r = self._core.reduce;
  s = self._core.select;
  c = self._core.cycle;
  d = self._core.datalog;
  sc = self._core.select_compile;
  t3 = self._engine."3-tree";

  # ── Tree Driver request predicates ──
  requestKinds = [
    "nearest"
    "parent"
    "children"
    "descendants"
    "scopesOf"
    "holds"
    "active"
    "instances"
    "scopes"
    "graph"
  ];

  knownReq = q: b.isAttrs q && b.any (k: q ? ${k}) requestKinds;

  # Evaluate any selector against Stage 4's solved Datalog model (supports aspects, relations, `where`, `nearest`, `via`, `targetOf`, `rule`!)
  scopeMatchesSel =
    decl: tree: act: targetScope: sel:
    (
      ast:
      if ast.__sel == "bool" then
        ast.val
      else if ast.__sel == "kind" then
        b.elem targetScope.kindKey (decl.subtypes.${h.renderKind ast.kind} or [ (h.renderKind ast.kind) ])
      else if ast.__sel == "instance" then
        targetScope.kindKey == h.renderKind ast.kind && targetScope.name == ast.name
      else if ast.__sel == "aspect" then
        act.solved.model.holds [
          "has:aspect:${h.renderKind ast.path}"
          targetScope.id
        ]
      else if ast.__sel == "kitRole" then
        act.solved.model.holds [
          "has:krole:${ast.kit}:${ast.role}"
          targetScope.id
        ]
      else if ast.__sel == "assemblyRole" then
        act.solved.model.holds [
          "has:arole:${ast.assembly}:${ast.role}"
          targetScope.id
        ]
      else if ast.__sel == "rel" then
        act.solved.model.holds [
          ast.rel
          targetScope.id
        ]
      else
        (
          comp:
          (
            solved:
            solved.model.holds [
              "__q"
              targetScope.id
            ]
          )
            (
              d.solveProgramWith
                {
                  ext = b.mapAttrs (
                    _: fn: ts:
                    fn (tree.scopeView.${b.elemAt ts 0} or (b.elemAt ts 0)) == true
                  ) comp.exts;
                }
                comp.rules
                (
                  tree.edbFacts
                  ++ act.memberFacts
                  ++ act.hasFacts
                  ++ b.concatLists (
                    h.mapAttrsToList (relName: _: act.solved.db."rel:${relName}".rows or [ ]) decl.relations
                  )
                )
            )
        )
          (sc.compile "q" [ "__q" ] ast)
    )
      (s.toAst sel);

  answerTreeReq =
    decl: tree: act: scope: q:
    if q ? nearest && h.isKindRef q.nearest then
      (
        found:
        if found == null then
          null
        else
          tree.scopeView.${found.id} or (t3.mkScopeViewWith tree.instData found)
      )
        (
          h.first (
            anc:
            b.elem anc.kindKey (
              decl.subtypes.${h.renderKind q.nearest.__kind} or [ (h.renderKind q.nearest.__kind) ]
            )
          ) scope.rup
        )
    else if q ? parent then
      if scope.parent == null then
        null
      else
        tree.scopeView.${scope.parent.id} or (t3.mkScopeViewWith tree.instData scope.parent)
    else if q ? children then
      map (c: tree.scopeView.${c.id} or (t3.mkScopeViewWith tree.instData c)) (
        b.filter (c: scopeMatchesSel decl tree act c q.children) scope.children
      )
    else if q ? descendants then
      map (c: tree.scopeView.${c.id} or (t3.mkScopeViewWith tree.instData c)) (
        b.filter (c: scopeMatchesSel decl tree act c q.descendants) scope.descendants
      )
    else if q ? scopesOf && h.isInstRef q.scopesOf then
      map (scObj: tree.scopeView.${scObj.id} or (t3.mkScopeViewWith tree.instData scObj)) (
        tree.byInst.${h.renderKind q.scopesOf.__inst.kind}.${q.scopesOf.__inst.name} or [ ]
      )
    else if q ? holds then
      scopeMatchesSel decl tree act scope q.holds
    else if q ? active then
      act.activeByScope.${scope.id} or [ ]
    else if q ? instances && h.isKindRef q.instances then
      b.concatMap (
        subK:
        h.mapAttrsToList (
          n: data:
          data
          // {
            name = n;
            kind = decl.kinds.${subK}.path;
            __inst = {
              kind = decl.kinds.${subK}.path;
              name = n;
            };
            _key = "inst:${subK}:${n}";
          }
        ) (tree.instData.${subK} or { })
      ) (decl.subtypes.${h.renderKind q.instances.__kind} or [ (h.renderKind q.instances.__kind) ])
    else if q ? scopes then
      map (scObj: tree.scopeView.${scObj.id} or (t3.mkScopeViewWith tree.instData scObj)) (
        b.filter (scObj: scopeMatchesSel decl tree act scObj q.scopes) tree.scopes
      )
    else if q ? graph then
      {
        scopes = map (
          scObj: tree.scopeView.${scObj.id} or (t3.mkScopeViewWith tree.instData scObj)
        ) tree.scopes;
        instances = tree.instData;
        inherit (act) active;
      }
    else
      null;

  # ── Upward receiver lookup & boundary interception (`wall` / `passUp` / `intercept`) ──
  sinkAtHolds =
    act: scope: sinkName: sinkDecl:
    !(sinkDecl ? at)
    || act.solved.model.holds [
      "sinkAt:${scope.kindKey}:${sinkName}"
      scope.id
    ];

  sinkIntoAtHolds =
    act: scope: sinkName: dir: targetSink: spec:
    !(h.isForwardSpec spec && spec ? at)
    || act.solved.model.holds [
      "sinkIntoAt:${scope.kindKey}:${sinkName}:${dir}:${targetSink}"
      scope.id
    ];

  boundaryMwForKind = kd: c.compose (kd.intercept or [ ]);

  # One boundary crossing. The whole element decides routing (dropped or not, which sink), so
  # routing never forces a value: values may depend on the fixpoint being routed. The value of a
  # `yen.many` stays lazy and gets the boundary per element, dropping elements it maps to null.
  boundaryOne =
    boundary: ctx: elem: v:
    if b.isAttrs v && v ? __yenEmit && h.isSinkRef v.__yenEmit.sink then
      (
        r:
        if r == null then
          null
        else
          r
          // {
            sinkRef = r.sinkRef or v.__yenEmit.sink;
            __wasEmit = true;
          }
      )
        (
          boundary ctx (
            elem
            // {
              sinkRef = v.__yenEmit.sink;
              value = v.__yenEmit.value;
            }
          )
        )
    else
      (r: if r == null then null else r // { __wasEmit = false; }) (
        boundary ctx (elem // { value = v; })
      );

  boundaryStep =
    boundary: ctx: elem:
    if b.isAttrs elem.value && elem.value ? __yenMany then
      (
        results:
        if results == [ ] then
          null
        else
          (b.removeAttrs (b.head results) [ "__wasEmit" ])
          // {
            value = h.many (
              map (
                r:
                if r.__wasEmit then
                  {
                    __yenEmit = {
                      sink = r.sinkRef;
                      inherit (r) value;
                    };
                  }
                else
                  r.value
              ) results
            );
          }
      )
        (b.filter (x: x != null) (map (boundaryOne boundary ctx elem) elem.value.__yenMany))
    else if b.isAttrs elem.value && elem.value ? __yenEmit && h.isSinkRef elem.value.__yenEmit.sink then
      (
        next:
        if next == null then
          null
        else
          next
          // {
            sink = if next ? sinkRef && h.isSinkRef next.sinkRef then next.sinkRef.__sink.name else next.sink;
          }
      )
        (
          boundary ctx (
            elem
            // {
              sinkRef = elem.value.__yenEmit.sink;
              value = elem.value.__yenEmit.value;
            }
          )
        )
    else
      boundary ctx elem;

  # Walk upward along `rup`, applying kind boundary interceptors when leaving a scope!
  routeUpward =
    decl: tree: act: rup: elem:
    if rup == [ ] then
      {
        receiver = null;
        inherit elem;
        blocked = false;
      }
    else
      (
        cur: rest:
        (
          kd:
          if
            kd != null
            && (kd.sinks or { }) ? ${elem.sink}
            && sinkAtHolds act cur elem.sink kd.sinks.${elem.sink}
          then
            {
              receiver = cur;
              inherit elem;
              blocked = false;
            }
          else
            (
              mw:
              (
                nextRecv:
                (
                  nextElem:
                  if nextElem == null then
                    {
                      receiver = null;
                      inherit elem;
                      blocked = true;
                    }
                  else
                    routeUpward decl tree act rest nextElem
                )
                  (
                    if kd != null && mw.boundary != null then
                      boundaryStep mw.boundary (
                        ancestorKindArgs decl tree cur
                        // {
                          scope = tree.scopeView.${cur.id} or (t3.mkScopeViewWith tree.instData cur);
                          __targetKind = if nextRecv == null then null else nextRecv.kindKey;
                          __targetDeclaredOn =
                            if nextRecv == null then
                              null
                            else
                              decl.sinkDeclared.${nextRecv.kindKey}.${elem.sink} or nextRecv.kindKey;
                          __subtypes = decl.subtypes;
                          __sinkDeclared = decl.sinkDeclared;
                        }
                      ) elem
                    else
                      elem
                  )
              )
                (findReceiverForRead decl tree act rest elem.sink)
            )
              (if kd != null then boundaryMwForKind kd else c.empty)
        )
          (decl.kinds.${cur.kindKey} or null)
      )
        (b.head rup)
        (b.tail rup);

  findReceiverForRead =
    decl: tree: act: rup: sinkName:
    h.first (
      scObj:
      (
        kd:
        kd != null && (kd.sinks or { }) ? ${sinkName} && sinkAtHolds act scObj sinkName kd.sinks.${sinkName}
      )
        (decl.kinds.${scObj.kindKey} or null)
    ) rup;

  # ── Build `sources` for a scope (with ancestor kinds respecting `extends`, sinks, tree, settings, peers) ──
  ancestorKindArgs =
    decl: tree: scope:
    b.foldl' (
      acc: anc:
      (
        view:
        b.foldl' (
          a2: superK:
          (leaf: if a2 ? ${leaf} then a2 else a2 // { ${leaf} = view; }) (
            b.elemAt decl.kinds.${superK}.path (b.length decl.kinds.${superK}.path - 1)
          )
        ) acc (decl.supertypes.${anc.kindKey} or [ anc.kindKey ])
      )
        (tree.scopeView.${anc.id} or (t3.mkScopeViewWith tree.instData anc))
    ) { } (b.filter (x: !(x.isMember or false)) scope.rup);

  emptyValForSink = sinkDecl: ((sinkDecl.reduce or r.list) [ ]).value;

  sinkSourceVal =
    decl: tree: act: memo: scope: sinkName:
    (
      recv:
      if recv == null then
        null
      else if (memo.${sinkName} or { }) ? ${recv.id} then
        memo.${sinkName}.${recv.id}.value
      else
        emptyValForSink decl.kinds.${recv.kindKey}.sinks.${sinkName}
    )
      (findReceiverForRead decl tree act scope.rup sinkName);

  mkSources =
    decl: tree: act: memo: scope: settings: memberCtx:
    (
      view: sinksMap: kindArgs: treeSrc: sinkMeta:
      kindArgs
      // sinksMap
      // {
        scope = view;
        self = view;
        parent =
          if scope.parent == null then
            null
          else
            (tree.scopeView.${scope.parent.id} or (t3.mkScopeViewWith tree.instData scope.parent));
        sinks = sinksMap;
        inherit settings;
        tree = treeSrc;
        __yenSinkMeta = sinkMeta;
      }
      // (if memberCtx == null then { } else memberCtx)
    )
      (tree.scopeView.${scope.id} or (t3.mkScopeViewWith tree.instData scope))
      (h.genAttrs decl.allSinkNames (sinkSourceVal decl tree act memo scope))
      (ancestorKindArgs decl tree scope)
      (c.mkTree (q: if knownReq q then answerTreeReq decl tree act scope q else null))
      {
        inherit (decl) subtypes;
        declared = decl.sinkDeclared;
        kindArgKeys = h.keySet (h.names (ancestorKindArgs decl tree scope));
        targets = h.genAttrs decl.allSinkNames (
          sn:
          (
            recv:
            if recv == null then
              null
            else
              {
                kind = recv.kindKey;
                declaredOn = decl.sinkDeclared.${recv.kindKey}.${sn} or recv.kindKey;
                inherit (recv) depth;
              }
          )
            (findReceiverForRead decl tree act scope.rup sn)
        );
      };

  scopeMwAtDepth =
    depth: mw:
    if mw.boundary == null then
      mw
    else
      mw
      // {
        after = sources: sinks: mw.after (sources // { __yenInterceptDepth = depth; }) sinks;
      };

  # Ancestor kind-level `intercept` middlewares apply outer-to-inner to Cycle components:
  # - Non-boundary middlewares (`interceptTree`, `isolateSource`, `wrap`) always run via `before`/`after`.
  # - Boundary-capable middlewares (`isolateSink`, `filterSink`, `redirect`) run in `after` ONLY when the
  #   emission's receiver is at or below `anc.depth` (otherwise they run once in `routeUpward`).
  # - Pure boundary middlewares (`wall`, `block`, `onBoundary`) have no-op `after` and run in `routeUpward`.
  scopeKindMiddleware =
    decl: scope:
    c.compose (
      b.concatMap (
        anc:
        if anc.isMember or false then
          [ ]
        else
          map (scopeMwAtDepth anc.depth) (
            b.filter c.isMiddleware (decl.kinds.${anc.kindKey}.intercept or [ ])
          )
      ) scope.up
    );

  # ── Collision-free partial arg filling (preserves unknown args like `config`, `pkgs`, `lib` for evalModules!) ──
  evalModReserved = [
    "pkgs"
    "lib"
    "config"
    "options"
    "modulesPath"
  ];

  fillElementFor =
    fromSink: isRaw: sources: val:
    if b.isAttrs val && val ? __yenLit then
      val.__yenLit
    else if isRaw || !(h.isCallable val) then
      val
    else
      (
        shadowed:
        (
          fillSrc:
          (
            fArgs:
            (
              known: unknown:
              if fArgs == { } then
                val fillSrc
              else if unknown == { } then
                val (b.intersectAttrs known fillSrc)
              else if known == { } then
                if b.isFunction val || (val ? __functionArgs) then val else val // { __functionArgs = fArgs; }
              else
                {
                  __functor = _: extra: val (b.intersectAttrs known fillSrc // extra);
                  __functionArgs = unknown;
                }
            )
              (b.intersectAttrs fillSrc fArgs)
              (b.removeAttrs fArgs (h.names fillSrc))
          )
            (h.fnArgs val)
        )
          (if shadowed == [ ] then sources else b.removeAttrs sources shadowed)
      )
        (
          b.filter (
            k:
            k != fromSink
            && (sources.__yenSinkMeta.targets or { }) ? ${k}
            && !((sources.__yenSinkMeta.kindArgKeys or { }) ? ${k})
          ) evalModReserved
        );

  fillElement = fillElementFor null;

  # Expand `yen.many`, `yen.emit`, and `null` emissions into flat emission records.
  unpackEmission =
    baseMeta: rawVal:
    if rawVal == null then
      [ ]
    else if b.isAttrs rawVal && rawVal ? __yenMany then
      b.concatLists (
        b.genList (i: unpackEmission (baseMeta // { multiIdx = i; }) (b.elemAt rawVal.__yenMany i)) (
          b.length rawVal.__yenMany
        )
      )
    else if b.isAttrs rawVal && rawVal ? __yenEmit && h.isSinkRef rawVal.__yenEmit.sink then
      [
        (
          baseMeta
          // {
            sink = rawVal.__yenEmit.sink.__sink.name;
            sinkRef = rawVal.__yenEmit.sink;
            value = rawVal.__yenEmit.value;
          }
        )
      ]
    else
      [ (baseMeta // { value = rawVal; }) ];

  flattenEmitVal =
    v:
    if v == null then
      [ ]
    else if b.isList v then
      b.concatMap flattenEmitVal v
    else if b.isAttrs v && v ? __yenMany then
      b.concatMap flattenEmitVal v.__yenMany
    else
      [ v ];

  mergeSinkVal =
    existing: added:
    if existing == null then
      added
    else
      h.many (
        (if b.isAttrs existing && existing ? __yenMany then existing.__yenMany else [ existing ])
        ++ (if b.isAttrs added && added ? __yenMany then added.__yenMany else [ added ])
      );

  expandCompEmits =
    rawOut:
    if !b.isAttrs rawOut || !(rawOut ? emit) then
      rawOut
    else
      (
        items:
        (
          valid: invalid:
          (
            base:
            b.foldl' (
              acc: ev:
              (
                sn:
                acc
                // {
                  ${sn} = mergeSinkVal (acc.${sn} or null) ev;
                }
              )
                ev.__yenEmit.sink.__sink.name
            ) base valid
          )
            (if invalid == [ ] then b.removeAttrs rawOut [ "emit" ] else rawOut // { emit = invalid; })
        )
          (b.filter (ev: b.isAttrs ev && ev ? __yenEmit && h.isSinkRef ev.__yenEmit.sink) items)
          (b.filter (ev: !(b.isAttrs ev && ev ? __yenEmit && h.isSinkRef ev.__yenEmit.sink)) items)
      )
        (flattenEmitVal rawOut.emit);

  # ── Run one unified Cycle component (`sources -> sinks`) with `wrap` + kind `intercept` ──
  runCycleComp =
    decl: tree: act: memo: scope: settings: memberCtx: wraps: comp:
    (
      mw:
      c.apply mw (src: expandCompEmits (comp src)) (mkSources decl tree act memo scope settings memberCtx)
    )
      # kind `intercept` errors are reported once, by `validateKind`; `wrap` errors land on `errors` here
      (c.compose ([ ((scopeKindMiddleware decl scope) // { errors = [ ]; }) ] ++ wraps));

  unpackRunList = baseMeta: errScopeId: allRuns: {
    emissions = b.concatLists (
      b.genList (
        ri:
        (
          sinkOut:
          b.concatMap (
            sk:
            if sk == "errors" || sk == "exports" then
              [ ]
            else if sk == "emit" then
              b.concatMap (
                ev:
                unpackEmission (
                  baseMeta
                  // {
                    fileIdx = ri;
                    multiIdx = 0;
                  }
                ) ev
              ) (h.toList sinkOut.emit)
            else
              [
                (
                  baseMeta
                  // {
                    sink = sk;
                    fileIdx = ri;
                    multiIdx = 0;
                    value = sinkOut.${sk};
                  }
                )
              ]
          ) (h.names sinkOut)
        )
          ((run: if b.isAttrs run then run else { }) (b.elemAt allRuns ri))
      ) (b.length allRuns)
    );
    emittedErrors = b.concatMap (
      run:
      map (
        errItem:
        if b.isAttrs errItem then
          h.errWith errScopeId (errItem.error or "error") (b.removeAttrs errItem [ "from" ])
        else
          h.err errScopeId (toString errItem)
      ) (h.toList (run.errors or [ ]))
    ) allRuns;
  };

  # Convert a declarative aspect + its `cycle` functions into unified sink/error emissions at `scope`.
  evalAspectAtScope =
    decl: tree: act: memo: peersByAsm: scope: aKey: asp:
    (
      settings:
      (
        # Declarative sinks + `emit` + `errors` wrapped as a Cycle component so `wrap` & `intercept` apply uniformly!
        declComp:
        (
          declRun: cycleRuns:
          unpackRunList {
            sink = "";
            from = scope;
            aspect = aKey;
            aspectRef = asp.ref;
            origin = "aspect:${aKey}";
          } scope.id ([ declRun ] ++ cycleRuns)
        )
          (runCycleComp decl tree act memo scope settings null asp.wraps declComp)
          (map (cy: runCycleComp decl tree act memo scope settings null asp.wraps cy.fn) asp.cycles)
      )
        (
          sources:
          (
            groupedSinks:
            b.mapAttrs (
              sn: items:
              (
                isRaw:
                if b.length items == 1 then
                  fillElement isRaw sources (b.head items).value
                else
                  h.many (map (it: fillElement isRaw sources it.value) items)
              )
                (
                  (recv: recv != null && (decl.kinds.${recv.kindKey}.sinks.${sn}.raw or false)) (
                    findReceiverForRead decl tree act scope.rup sn
                  )
                )
            ) groupedSinks
            // (
              if asp.emits == [ ] then { } else { emit = map (e: fillElement false sources e.value) asp.emits; }
            )
            // (
              if asp.errorsElems == [ ] then
                { }
              else
                {
                  errors = b.concatMap (e: h.toList (fillElement false sources e.value)) asp.errorsElems;
                }
            )
          )
            (b.groupBy (x: x.sink) asp.sinks)
        )
    )
      (act.settings.${aKey}.${scope.id} or { });

  # Evaluate one assembly role binding directly on real scope `S` (role sinks, `emit`, `cycle`, `errors`, `exports`)!
  evalMember =
    decl: tree: act: memo: peersByAsm: bnd:
    (
      rd: scObj: memberCtx:
      (
        roleSinkKeys:
        (
          comp:
          (
            run:
            (
              extraCycle:
              (
                allRuns:
                (
                  rawExports:
                  (expCheckErrs: {
                    inherit (bnd) assemblyName roleName;
                    scopeId = scObj.id;
                    exports = rawExports;
                    emissions = b.concatLists (
                      b.genList (
                        ri:
                        (
                          rn:
                          b.concatMap (
                            sk:
                            if sk == "errors" || sk == "exports" then
                              [ ]
                            else if sk == "emit" then
                              b.concatMap (
                                ev:
                                unpackEmission {
                                  sink = "";
                                  from = scObj;
                                  aspect = "arole:${bnd.assemblyName}:${bnd.roleName}";
                                  aspectRef = bnd.asmRoleRef;
                                  origin = "assembly:${bnd.assemblyName}.${bnd.roleName}";
                                  fileIdx = ri;
                                  multiIdx = 0;
                                } ev
                              ) (h.toList rn.emit)
                            else
                              [
                                {
                                  sink = sk;
                                  from = scObj;
                                  aspect = "arole:${bnd.assemblyName}:${bnd.roleName}";
                                  aspectRef = bnd.asmRoleRef;
                                  origin = "assembly:${bnd.assemblyName}.${bnd.roleName}";
                                  fileIdx = ri;
                                  multiIdx = 0;
                                  value = rn.${sk};
                                }
                              ]
                          ) (h.names (if b.isAttrs rn then rn else { }))
                        )
                          (b.elemAt allRuns ri)
                      ) (b.length allRuns)
                    );
                    emittedErrors =
                      expCheckErrs
                      ++ b.concatMap (
                        rn:
                        map (
                          errItem:
                          if b.isAttrs errItem then
                            h.errWith scObj.id (errItem.error or "error") (b.removeAttrs errItem [ "from" ])
                          else
                            h.err scObj.id (toString errItem)
                        ) (h.toList (rn.errors or [ ]))
                      ) allRuns;
                  })
                    (
                      b.concatLists (
                        h.mapAttrsToList (
                          ek: eType:
                          if rawExports ? ${ek} then
                            t.checkWith decl.subtypes "assembly:${bnd.assemblyName}.${bnd.roleName}" [
                              "exports"
                              ek
                            ] eType rawExports.${ek}
                          else if (t.toType eType).hasDefault then
                            [ ]
                          else
                            [
                              (h.errWith "assembly:${bnd.assemblyName}.${bnd.roleName}" "missing required export `${ek}`" {
                                code = "missing-export";
                                assembly = bnd.assemblyName;
                                role = bnd.roleName;
                                path = [
                                  "exports"
                                  ek
                                ];
                                fix = "return `exports.${ek}` from `emit` or `cycle` in role `${bnd.roleName}`";
                              })
                            ]
                        ) bnd.exportsSchema
                      )
                    )
                )
                  (
                    b.foldl' (acc: rn: acc // (if b.isAttrs (rn.exports or null) then rn.exports else { })) { } allRuns
                  )
              )
                ([ run ] ++ extraCycle)
            )
              (
                if rd ? cycle then
                  [
                    (runCycleComp decl tree act memo scObj bnd.roleSettings memberCtx (h.toList (
                      rd.wrap or [ ]
                    )) rd.cycle)
                  ]
                else
                  [ ]
              )
          )
            (runCycleComp decl tree act memo scObj bnd.roleSettings memberCtx (h.toList (rd.wrap or [ ])) comp)
        )
          (
            sources:
            (
              emittedVal:
              (
                emittedAttrs:
                h.genAttrs roleSinkKeys (
                  sk:
                  (isRaw: fillElement isRaw sources rd.${sk}) (
                    (recv: recv != null && (decl.kinds.${recv.kindKey}.sinks.${sk}.raw or false)) (
                      findReceiverForRead decl tree act scObj.rup sk
                    )
                  )
                )
                // (if rd ? errors then { errors = h.toList (fillElement false sources rd.errors); } else { })
                // emittedAttrs
              )
                (
                  if emittedVal == null then
                    { }
                  else if
                    b.isList emittedVal || (b.isAttrs emittedVal && (emittedVal ? __yenEmit || emittedVal ? __yenMany))
                  then
                    { emit = emittedVal; }
                  else if b.isAttrs emittedVal then
                    emittedVal
                  else
                    { }
                )
            )
              (if rd ? emit then fillElement false sources rd.emit else null)
          )
      )
        (b.filter (k: b.elem k decl.allSinkNames) (h.names rd))
    )
      bnd.roleDecl
      bnd.scope
      {
        assembly = bnd.assemblyRef;
        role = bnd.roleRef;
        peers = peersByAsm.${bnd.assemblyName} or { };
        inherit (bnd) slots;
      };

  # ── Build assembly-isolated `peers.<role>.{ all, one, maybe }` ──
  buildPeersForAsm =
    tree: memberExports: asm: asmBindings:
    h.genAttrs (h.names asm.roles) (
      rn:
      (
        roleBnds:
        (entries: {
          all = entries;
          one =
            if b.length entries == 1 then
              b.head entries
            else
              {
                scope = null;
                self = null;
                settings = { };
                exports = { };
                __peerCardinalityErr = {
                  assembly = asm.name;
                  role = rn;
                  want = 1;
                  got = b.length entries;
                };
              };
          maybe =
            if entries == [ ] then
              null
            else if b.length entries == 1 then
              b.head entries
            else
              {
                scope = null;
                self = null;
                settings = { };
                exports = { };
                __peerCardinalityErr = {
                  assembly = asm.name;
                  role = rn;
                  want = "0..1";
                  got = b.length entries;
                };
              };
        })
          (
            map (
              bnd:
              (pView: {
                scope = pView;
                self = pView;
                settings = bnd.roleSettings;
                exports = memberExports.${asm.name}.${rn}.${bnd.scope.id} or { };
              })
                (tree.scopeView.${bnd.scope.id} or (t3.mkScopeViewWith tree.instData bnd.scope))
            ) roleBnds
          )
      )
        (b.filter (bnd: bnd.roleName == rn) asmBindings)
    );

  # ── Static reachability of active `(sink, receiver)` pairs so `into`/`intoParent` ONLY fires on non-empty sinks! ──
  forwardTargetsOf =
    decl: tree: act: node:
    (
      scObj:
      (
        kd:
        if kd == null || !((kd.sinks or { }) ? ${node.sink}) then
          [ ]
        else
          (
            sDecl:
            (
              hop:
              b.concatMap (hop false "into" (if b.isAttrs (sDecl.into or null) then sDecl.into else { })) (
                h.names (if b.isAttrs (sDecl.into or null) then sDecl.into else { })
              )
              ++ b.concatMap (hop true "intoParent" (
                if b.isAttrs (sDecl.intoParent or null) then sDecl.intoParent else { }
              )) (h.names (if b.isAttrs (sDecl.intoParent or null) then sDecl.intoParent else { }))
            )
              (
                strictParent: dir: fwdMap: targetSink:
                if !(sinkIntoAtHolds act scObj node.sink dir targetSink fwdMap.${targetSink}) then
                  [ ]
                else
                  (
                    startRup:
                    (
                      recv:
                      h.optional (recv != null) {
                        key = "${targetSink}@${recv.id}";
                        sink = targetSink;
                        recvId = recv.id;
                      }
                    )
                      (findReceiverForRead decl tree act startRup targetSink)
                  )
                    (if strictParent && scObj.parent != null then scObj.parent.rup else scObj.rup)
              )
          )
            kd.sinks.${node.sink}
      )
        (decl.kinds.${scObj.kindKey} or null)
    )
      act.byId.${node.recvId};

  activeReceiversFrom =
    decl: tree: act: directRouted:
    h.keySet (
      map (n: n.key) (
        b.genericClosure {
          startSet = b.concatMap (
            x:
            h.optional (x.receiver != null) {
              key = "${x.elem.sink}@${x.receiver.id}";
              sink = x.elem.sink;
              recvId = x.receiver.id;
            }
          ) directRouted;
          operator = forwardTargetsOf decl tree act;
        }
      )
    );

  # ── Sink forwarding (`into` and `intoParent`) through unified `runCycleComp` ──
  runForwardTarget =
    decl: tree: act: memo: peersByAsm: scObj: kd: sn: strictParent: dir: targetSink: rawSpec:
    if !(sinkIntoAtHolds act scObj sn dir targetSink rawSpec) then
      [ ]
    else
      (
        isSpec:
        (
          emitVal: wraps: emitFrom: sinkRef: origin:
          (
            comp:
            (run: [
              {
                emissions = [
                  {
                    sink = targetSink;
                    from = emitFrom;
                    forwardFrom = scObj.id;
                    fromSink = sn;
                    aspect = "sink:${scObj.kindKey}.${sn}";
                    aspectRef = sinkRef;
                    inherit origin;
                    fileIdx = 0;
                    multiIdx = 0;
                    isForward = true;
                    value = run.${targetSink} or null;
                  }
                ];
                emittedErrors = map (
                  errItem:
                  if b.isAttrs errItem then
                    h.errWith scObj.id (errItem.error or "error") (b.removeAttrs errItem [ "from" ])
                  else
                    h.err scObj.id (toString errItem)
                ) (h.toList (run.errors or [ ]));
              }
            ])
              (runCycleComp decl tree act memo scObj { } null wraps comp)
          )
            (
              sources:
              (
                res:
                if
                  h.isPlainAttrs res
                  && (
                    (
                      res ? emit
                      && b.any (ev: b.isAttrs ev && ev ? __yenEmit && h.isSinkRef ev.__yenEmit.sink) (
                        flattenEmitVal res.emit
                      )
                    )
                    || (res ? ${targetSink} && (res ? errors || res ? emit))
                  )
                then
                  res
                else
                  { ${targetSink} = res; }
              )
                (fillElementFor sn false sources emitVal)
            )
        )
          (if isSpec then rawSpec.emit else rawSpec)
          (if isSpec then h.toList (rawSpec.wrap or [ ]) else [ ])
          (if strictParent && scObj.parent != null then scObj.parent else scObj)
          {
            __sink = {
              kind = kd.path;
              name = sn;
            };
            _key = "sink:${scObj.kindKey}:${sn}";
            name = sn;
          }
          "sink:${scObj.kindKey}.${sn}->${targetSink}"
      )
        (h.isForwardSpec rawSpec);

  sinkForwardRuns =
    decl: tree: act: activeRecvs: memo: peersByAsm:
    b.concatMap (
      sn:
      b.concatMap (
        scObj:
        (
          kd:
          if
            kd == null
            || !((kd.sinks or { }) ? ${sn})
            || !(activeRecvs ? "${sn}@${scObj.id}")
            || !(sinkAtHolds act scObj sn kd.sinks.${sn})
          then
            [ ]
          else
            (
              sDecl:
              b.concatLists (
                h.mapAttrsToList (runForwardTarget decl tree act memo peersByAsm scObj kd sn false "into") (
                  if b.isAttrs (sDecl.into or null) then sDecl.into else { }
                )
              )
              ++ b.concatLists (
                h.mapAttrsToList (runForwardTarget decl tree act memo peersByAsm scObj kd sn true "intoParent") (
                  if b.isAttrs (sDecl.intoParent or null) then sDecl.intoParent else { }
                )
              )
            )
              kd.sinks.${sn}
        )
          (decl.kinds.${scObj.kindKey} or null)
      ) tree.scopes
    ) decl.allSinkNames;

  # ── Structural dedup key & reduction at each `(sinkName, receiver)` ──
  dedupKey =
    routed:
    if routed.elem.isForward or false then
      "fwd:${routed.elem.fromSink}@${routed.elem.forwardFrom}->${routed.elem.sink}@${routed.receiver.id}#${toString routed.elem.multiIdx}"
    else
      "dir:${routed.elem.aspect}#${toString routed.elem.fileIdx}#${toString routed.elem.multiIdx}@${routed.elem.from.id}->${routed.elem.sink}@${routed.receiver.id}";

  expandRouted =
    routedItems:
    b.concatMap (x: map (e: x // { elem = e; }) (unpackEmission x.elem x.elem.value)) routedItems;

  reduceReceiver =
    decl: sn: recv: routedItems:
    (
      sDecl:
      (
        deduped:
        (
          ofErrs:
          (red: {
            inherit (red) value;
            elements = deduped;
            errors =
              ofErrs
              ++ map (
                e:
                e
                // {
                  from = recv.id;
                  sink = sn;
                }
              ) red.errors;
          })
            (
              (sDecl.reduce or r.list) (
                map (x: {
                  from = x.elem.forwardFrom or x.elem.from.id;
                  inherit (x.elem)
                    aspect
                    origin
                    value
                    multiIdx
                    sink
                    ;
                }) deduped
              )
            )
        )
          (
            if !(sDecl ? of) then
              [ ]
            else
              b.concatMap (
                x:
                t.checkWith decl.subtypes "${x.elem.origin}@${x.elem.forwardFrom or x.elem.from.id}" [
                  sn
                ] sDecl.of x.elem.value
              ) deduped
          )
      )
        (h.uniqBy dedupKey (expandRouted routedItems))
    )
      decl.kinds.${recv.kindKey}.sinks.${sn};

  buildMemberExports =
    runs:
    b.foldl' (
      acc: mr:
      acc
      // {
        ${mr.assemblyName} = (acc.${mr.assemblyName} or { }) // {
          ${mr.roleName} = (acc.${mr.assemblyName}.${mr.roleName} or { }) // {
            ${mr.scopeId} = mr.exports;
          };
        };
      }
    ) { } runs;

  sinkDeclaredMap =
    decl:
    b.mapAttrs (kKey: kd: b.mapAttrs (_: sDecl: sDecl.declaredOn or kKey) (kd.sinks or { })) decl.kinds;

  # ── Main Stage 5 reactive fixpoint runner ──
  route =
    decl0: tree: act:
    (
      decl:
      h.fix (
        st:
        (
          aspectRuns: memberRuns:
          (
            memberExports:
            (
              peersByAsm:
              (
                directEmits:
                (
                  directRouted:
                  (
                    activeRecvs:
                    (
                      fwdRuns:
                      (
                        fwdRouted:
                        (
                          routedAll:
                          (
                            landed: orphanErrs:
                            (
                              bySinkAndRecv:
                              (memo: {
                                inherit
                                  memo
                                  peersByAsm
                                  memberExports
                                  ;
                                reduced = b.mapAttrs (_: b.mapAttrs (_: x: x.value)) memo;
                                edges = map (x: {
                                  sink = x.elem.sink;
                                  from = x.elem.forwardFrom or x.elem.from.id;
                                  to = x.receiver.id;
                                  aspect = x.elem.aspect;
                                  aspectRef = x.elem.aspectRef;
                                  origin = x.elem.origin;
                                  isForward = x.elem.isForward or false;
                                }) landed;
                                routeErrors =
                                  orphanErrs
                                  ++ b.concatMap (x: x.emittedErrors) aspectRuns
                                  ++ b.concatMap (x: x.emittedErrors) memberRuns
                                  ++ b.concatMap (x: x.emittedErrors) fwdRuns
                                  ++ b.concatLists (
                                    h.mapAttrsToList (_: perRecv: b.concatLists (h.mapAttrsToList (_: x: x.errors) perRecv)) memo
                                  );
                                rootSources = mkSources decl tree act memo tree.root { } null;
                              })
                                (
                                  h.genAttrs decl.allSinkNames (
                                    sn:
                                    b.mapAttrs (recvId: items: reduceReceiver decl sn act.byId.${recvId} items) (
                                      b.groupBy (x: x.receiver.id) (bySinkAndRecv.${sn} or [ ])
                                    )
                                  )
                                )
                            )
                              (b.groupBy (x: x.elem.sink) landed)
                          )
                            (b.filter (x: x.receiver != null) routedAll)
                            (
                              b.concatMap (
                                x:
                                if x.receiver != null || x.blocked || x.elem.value == null then
                                  [ ]
                                else if !(b.elem x.elem.sink decl.allSinkNames) then
                                  [
                                    (h.errWith x.elem.origin "unknown sink `${x.elem.sink}` emitted from `${x.elem.from.id}`" {
                                      code = "unknown-sink";
                                      sink = x.elem.sink;
                                      from = x.elem.from.id;
                                      near = h.near x.elem.sink decl.allSinkNames;
                                      want = decl.allSinkNames;
                                      fix =
                                        if x.elem.sink == "tree" then
                                          "call `tree.instances` / `tree.select` directly instead of returning `tree = [ ... ]` (removed in Yen 2.0)"
                                        else
                                          "declare `sinks.${x.elem.sink}` on an ancestor kind";
                                    })
                                  ]
                                else
                                  (
                                    anyAllowOrphan:
                                    h.optional (!anyAllowOrphan) (
                                      h.errWith x.elem.origin
                                        "orphan emission to sink `${x.elem.sink}` from `${x.elem.from.id}` (no receiver above)"
                                        {
                                          code = "orphan-sink";
                                          sink = x.elem.sink;
                                          from = x.elem.from.id;
                                          fix = "declare `sinks.${x.elem.sink}` on an ancestor kind or set `allowOrphan = true`";
                                        }
                                    )
                                  )
                                    (b.any (kd: (kd.sinks.${x.elem.sink}.allowOrphan or false)) (b.attrValues decl.kinds))
                              ) routedAll
                            )
                        )
                          (directRouted ++ fwdRouted)
                      )
                        (map (e: routeUpward decl tree act e.from.rup e) (b.concatMap (x: x.emissions) fwdRuns))
                    )
                      (sinkForwardRuns decl tree act activeRecvs st.memo peersByAsm)
                  )
                    (activeReceiversFrom decl tree act directRouted)
                )
                  (map (e: routeUpward decl tree act e.from.rup e) directEmits)
              )
                (b.concatMap (x: x.emissions) aspectRuns ++ b.concatMap (x: x.emissions) memberRuns)
            )
              (
                b.mapAttrs (
                  asmName: asm:
                  buildPeersForAsm tree memberExports asm (
                    b.filter (bnd: bnd.assemblyName == asmName) act.memberBindings
                  )
                ) decl.assemblies
              )
          )
            (buildMemberExports memberRuns)
        )
          (b.concatMap (
            scObj:
            map (aKey: evalAspectAtScope decl tree act st.memo st.peersByAsm scObj aKey decl.aspects.${aKey}) (
              act.activeByScope.${scObj.id} or [ ]
            )
          ) tree.scopes)
          (map (evalMember decl tree act st.memo st.peersByAsm) act.memberBindings)
      )
    )
      (decl0 // { sinkDeclared = sinkDeclaredMap decl0; });
in
{
  inherit route;
}
