# Stage 5: Unified Cycle.js Reactive Fixpoint Engine (`sources -> sinks`).
# - Declarative aspects, `cycle` components, and kit roles all run through ONE reactive pipeline.
# - Tree Driver (`tree.select` + `sinks.tree` requests, zero `throw`, 100% tracked in `graph.reads`).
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

  # ── Tree Driver request identity (canonical JSON over AST/refs — zero `throw`!) ──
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

  reqValKey =
    v:
    if h.isRef v then
      h.refKey v
    else if b.isAttrs v && v ? __sel then
      s.selKey v
    else if b.isBool v || b.isInt v || b.isString v || v == null then
      v
    else
      s.selKey (s.toAst v);

  reqKey =
    q:
    if !b.isAttrs q then
      "bad"
    else
      b.toJSON (b.mapAttrs (_: reqValKey) (b.intersectAttrs (h.keySet requestKinds) q));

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
      (found: if found == null then null else tree.scopeView.${found.id} or (t3.mkScopeView found)) (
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
        tree.scopeView.${scope.parent.id} or (t3.mkScopeView scope.parent)
    else if q ? children then
      map (c: tree.scopeView.${c.id} or (t3.mkScopeView c)) (
        b.filter (c: scopeMatchesSel decl tree act c q.children) scope.children
      )
    else if q ? descendants then
      map (c: tree.scopeView.${c.id} or (t3.mkScopeView c)) (
        b.filter (c: scopeMatchesSel decl tree act c q.descendants) scope.descendants
      )
    else if q ? scopesOf && h.isInstRef q.scopesOf then
      map (scObj: tree.scopeView.${scObj.id} or (t3.mkScopeView scObj)) (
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
      map (scObj: tree.scopeView.${scObj.id} or (t3.mkScopeView scObj)) (
        b.filter (scObj: scopeMatchesSel decl tree act scObj q.scopes) tree.scopes
      )
    else if q ? graph then
      {
        scopes = map (scObj: tree.scopeView.${scObj.id} or (t3.mkScopeView scObj)) tree.scopes;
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

  boundaryMwForKind =
    kd:
    c.compose ((h.optional (kd.wall or false) (c.wall (kd.passUp or [ ]))) ++ (kd.intercept or [ ]));

  # One boundary crossing. The whole element decides routing (dropped or not, which sink), so
  # routing never forces a value: values may depend on the fixpoint being routed. The value of a
  # `yen.many` stays lazy and gets the boundary per element, dropping elements it maps to null.
  boundaryStep =
    boundary: ctx: elem:
    (
      next:
      if next == null then
        null
      else
        next
        // {
          value =
            if b.isAttrs elem.value && elem.value ? __yenMany then
              h.many (
                b.concatMap (
                  v: (r: if r == null then [ ] else [ r.value ]) (boundary ctx (elem // { value = v; }))
                ) elem.value.__yenMany
              )
            else
              next.value;
        }
    )
      (boundary ctx elem);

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
                    boundaryStep mw.boundary { scope = tree.scopeView.${cur.id} or (t3.mkScopeView cur); } elem
                  else
                    elem
                )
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
        (tree.scopeView.${anc.id} or (t3.mkScopeView anc))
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
    decl: tree: act: memo: peersByAsm: scope: settings: reqs:
    (
      view: sinksMap: kindArgs: treeSrc:
      kindArgs
      // sinksMap
      // {
        scope = view;
        self = view;
        sinks = sinksMap;
        inherit settings;
        tree = treeSrc;
      }
      // (
        if scope.isMember or false then
          {
            assembly = scope.assemblyRef;
            role = scope.roleRef;
            peers = peersByAsm.${scope.assemblyName} or { };
          }
        else
          { }
      )
    )
      (tree.scopeView.${scope.id} or (t3.mkScopeView scope))
      (h.genAttrs decl.allSinkNames (sinkSourceVal decl tree act memo scope))
      (ancestorKindArgs decl tree scope)
      {
        select =
          q:
          if b.any (rItem: knownReq rItem && reqKey rItem == reqKey q) reqs then
            answerTreeReq decl tree act scope q
          else
            null;
      };

  # Ancestor kind-level `intercept` middlewares (applied outer-to-inner to Cycle components!)
  scopeKindMiddleware =
    decl: scope:
    c.compose (
      b.concatMap (
        anc: if anc.isMember or false then [ ] else (decl.kinds.${anc.kindKey}.intercept or [ ])
      ) scope.up
    );

  # ── Collision-free partial arg filling (preserves unknown args like `config`, `pkgs`, `lib` for evalModules!) ──
  fillElement =
    isRaw: sources: val:
    if b.isAttrs val && val ? __yenLit then
      val.__yenLit
    else if isRaw || !b.isFunction val then
      val
    else
      (
        fArgs:
        (
          known: unknown:
          if fArgs == { } then
            val sources
          else if unknown == { } then
            val (b.intersectAttrs known sources)
          else if known == { } then
            val
          else
            {
              __functor = _: extra: val (b.intersectAttrs known sources // extra);
              __functionArgs = unknown;
            }
        )
          (b.intersectAttrs sources fArgs)
          (b.removeAttrs fArgs (h.names sources))
      )
        (b.functionArgs val);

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
            value = rawVal.__yenEmit.value;
          }
        )
      ]
    else
      [ (baseMeta // { value = rawVal; }) ];

  # ── Run one unified Cycle component (`sources -> sinks`) with `wrap` + kind `intercept` ──
  runCycleComp =
    decl: tree: act: memo: peersByAsm: scope: aspKey: aspRef: origin: fileIdx: settings: wraps: comp:
    (
      mw:
      (outFix: {
        sinks = outFix;
        requests = h.toList (outFix.tree or [ ]);
        reqErrors = map (
          q:
          h.errWith origin "aspect `${aspKey}` at `${scope.id}`: unknown tree request" {
            code = "tree-request";
            fix = "use one of: ${b.concatStringsSep ", " requestKinds}";
          }
        ) (b.filter (q: !(knownReq q)) (h.toList (outFix.tree or [ ])));
        reads = map (q: {
          from = scope.id;
          aspect = aspKey;
          aspectRef = aspRef;
          request = reqKey q;
          wholeFleet = b.isAttrs q && q ? graph;
        }) (b.filter knownReq (h.toList (outFix.tree or [ ])));
      })
        (
          h.fix (
            out:
            c.apply mw comp (
              mkSources decl tree act memo peersByAsm scope settings (h.toList (out.tree or [ ]))
            )
          )
        )
    )
      # kind `intercept` errors are reported once, by `validateKind`; `wrap` errors land on `errors` here
      (c.compose ([ ((scopeKindMiddleware decl scope) // { errors = [ ]; }) ] ++ wraps));

  # Convert a declarative aspect + its `cycle` functions into unified sink/error/read emissions at `scope`.
  evalAspectAtScope =
    decl: tree: act: memo: peersByAsm: scope: aKey: asp:
    (
      settings:
      (
        # Declarative sinks + `emit` + `errors` wrapped as a Cycle component so `wrap` & `intercept` apply uniformly!
        declComp:
        (
          declRun: cycleRuns:
          (allRuns: {
            emissions = b.concatLists (
              b.genList (
                ri:
                (
                  run:
                  (
                    sinkOut:
                    b.concatMap (
                      sk:
                      if sk == "tree" || sk == "errors" || sk == "exports" then
                        [ ]
                      else if sk == "emit" then
                        b.concatMap (
                          ev:
                          unpackEmission {
                            sink = "";
                            from = scope;
                            aspect = aKey;
                            aspectRef = asp.ref;
                            origin = "aspect:${aKey}";
                            fileIdx = ri;
                            multiIdx = 0;
                          } ev
                        ) (h.toList sinkOut.emit)
                      else
                        [
                          {
                            sink = sk;
                            from = scope;
                            aspect = aKey;
                            aspectRef = asp.ref;
                            origin = "aspect:${aKey}";
                            fileIdx = ri;
                            multiIdx = 0;
                            value = sinkOut.${sk};
                          }
                        ]
                    ) (h.names sinkOut)
                  )
                    (if b.isAttrs run.sinks then run.sinks else { })
                )
                  (b.elemAt allRuns ri)
              ) (b.length allRuns)
            );
            emittedErrors = b.concatMap (
              run:
              map (
                errItem:
                if b.isAttrs errItem then
                  h.errWith scope.id (errItem.error or "error") (b.removeAttrs errItem [ "from" ])
                else
                  h.err scope.id (toString errItem)
              ) (h.toList (run.sinks.errors or [ ]))
            ) allRuns;
            reqErrors = b.concatMap (x: x.reqErrors) allRuns;
            reads = b.concatMap (x: x.reads) allRuns;
          })
            ([ declRun ] ++ cycleRuns)
        )
          (runCycleComp decl tree act memo peersByAsm scope aKey asp.ref "aspect:${aKey}" 0 settings asp.wraps
            declComp
          )
          (
            map (
              cy:
              runCycleComp decl tree act memo peersByAsm scope aKey asp.ref cy.origin cy.fileIdx settings
                asp.wraps
                cy.fn
            ) asp.cycles
          )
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

  # Evaluate one assembly `_member` scope (role sinks, `emit`, `cycle`, `errors`, and assembly-isolated `exports`)!
  evalMember =
    decl: tree: act: memo: peersByAsm: m:
    (
      rd:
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
                    memberId = m.id;
                    exports = rawExports;
                    emissions = b.concatLists (
                      b.genList (
                        ri:
                        (
                          rn:
                          b.concatMap (
                            sk:
                            if sk == "tree" || sk == "errors" || sk == "exports" then
                              [ ]
                            else if sk == "emit" then
                              b.concatMap (
                                ev:
                                unpackEmission {
                                  sink = "";
                                  from = m;
                                  aspect = "arole:${m.assemblyName}:${m.roleName}";
                                  aspectRef = m.asmRoleRef;
                                  origin = "assembly:${m.assemblyName}.${m.roleName}";
                                  fileIdx = ri;
                                  multiIdx = 0;
                                } ev
                              ) (h.toList rn.sinks.emit)
                            else
                              [
                                {
                                  sink = sk;
                                  from = m;
                                  aspect = "arole:${m.assemblyName}:${m.roleName}";
                                  aspectRef = m.asmRoleRef;
                                  origin = "assembly:${m.assemblyName}.${m.roleName}";
                                  fileIdx = ri;
                                  multiIdx = 0;
                                  value = rn.sinks.${sk};
                                }
                              ]
                          ) (h.names (if b.isAttrs rn.sinks then rn.sinks else { }))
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
                            h.errWith m.id (errItem.error or "error") (b.removeAttrs errItem [ "from" ])
                          else
                            h.err m.id (toString errItem)
                        ) (h.toList (rn.sinks.errors or [ ]))
                      ) allRuns;
                    reqErrors = b.concatMap (x: x.reqErrors) allRuns;
                    reads = b.concatMap (x: x.reads) allRuns;
                  })
                    (
                      b.concatLists (
                        h.mapAttrsToList (
                          ek: eType:
                          if rawExports ? ${ek} then
                            t.checkWith decl.subtypes "assembly:${m.assemblyName}.${m.roleName}" [
                              "exports"
                              ek
                            ] eType rawExports.${ek}
                          else if (t.toType eType).hasDefault then
                            [ ]
                          else
                            [
                              (h.errWith "assembly:${m.assemblyName}.${m.roleName}" "missing required export `${ek}`" {
                                code = "missing-export";
                                assembly = m.assemblyName;
                                role = m.roleName;
                                path = [
                                  "exports"
                                  ek
                                ];
                                fix = "return `exports.${ek}` from `emit` or `cycle` in role `${m.roleName}`";
                              })
                            ]
                        ) m.exportsSchema
                      )
                    )
                )
                  (
                    b.foldl' (
                      acc: rn: acc // (if b.isAttrs (rn.sinks.exports or null) then rn.sinks.exports else { })
                    ) { } allRuns
                  )
              )
                ([ run ] ++ extraCycle)
            )
              (
                if rd ? cycle then
                  [
                    (runCycleComp decl tree act memo peersByAsm m "arole:${m.assemblyName}:${m.roleName}" m.asmRoleRef
                      "assembly:${m.assemblyName}.${m.roleName}"
                      1
                      m.roleSettings
                      (h.toList (rd.wrap or [ ]))
                      rd.cycle
                    )
                  ]
                else
                  [ ]
              )
          )
            (
              runCycleComp decl tree act memo peersByAsm m "arole:${m.assemblyName}:${m.roleName}" m.asmRoleRef
                "assembly:${m.assemblyName}.${m.roleName}"
                0
                m.roleSettings
                (h.toList (rd.wrap or [ ]))
                comp
            )
        )
          (
            sources:
            (
              emittedObj:
              h.genAttrs roleSinkKeys (
                sk:
                (isRaw: fillElement isRaw sources rd.${sk}) (
                  (recv: recv != null && (decl.kinds.${recv.kindKey}.sinks.${sk}.raw or false)) (
                    findReceiverForRead decl tree act m.rup sk
                  )
                )
              )
              // (if rd ? errors then { errors = h.toList (fillElement false sources rd.errors); } else { })
              // (if b.isAttrs emittedObj then emittedObj else { })
            )
              (if rd ? emit then fillElement false sources rd.emit else { })
          )
      )
        (b.filter (k: b.elem k decl.allSinkNames) (h.names rd))
    )
      m.roleDecl;

  # ── Build assembly-isolated `peers.<role>.{ all, one, maybe }` ──
  buildPeersForAsm =
    tree: memberExports: asm: asmMembers:
    h.genAttrs (h.names asm.roles) (
      rn:
      (
        roleMems:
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
              m:
              (pView: {
                scope = pView;
                self = pView;
                settings = m.roleSettings;
                exports = memberExports.${m.id} or { };
              })
                (tree.scopeView.${m.parent.id} or (t3.mkScopeView m.parent))
            ) roleMems
          )
      )
        (b.filter (m: m.roleName == rn) asmMembers)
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
              b.concatMap (hop false) (h.names (sDecl.into or { }))
              ++ b.concatMap (hop true) (h.names (sDecl.intoParent or { }))
            )
              (
                strictParent: targetSink:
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

  # ── Sink forwarding (`into` and `intoParent`) ──
  sinkForwardEmissions =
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
              (
                sources:
                (mkForwards: mkForwards false (sDecl.into or { }) ++ mkForwards true (sDecl.intoParent or { })) (
                  strictParent: fwdMap:
                  b.concatLists (
                    h.mapAttrsToList (targetSink: fn: [
                      {
                        sink = targetSink;
                        from = if strictParent && scObj.parent != null then scObj.parent else scObj;
                        forwardFrom = scObj.id;
                        fromSink = sn;
                        aspect = "sink:${scObj.kindKey}.${sn}";
                        aspectRef = {
                          __sink = {
                            kind = kd.path;
                            name = sn;
                          };
                          _key = "sink:${scObj.kindKey}:${sn}";
                          name = sn;
                        };
                        origin = "sink:${scObj.kindKey}.${sn}->${targetSink}";
                        fileIdx = 0;
                        multiIdx = 0;
                        isForward = true;
                        value = fillElement false sources fn;
                      }
                    ]) fwdMap
                  )
                )
              )
                (mkSources decl tree act memo peersByAsm scObj { } [ ])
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

  # ── Main Stage 5 reactive fixpoint runner ──
  route =
    decl: tree: act:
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
                            reads = b.concatMap (x: x.reads) aspectRuns ++ b.concatMap (x: x.reads) memberRuns;
                            routeErrors =
                              orphanErrs
                              ++ b.concatMap (x: x.emittedErrors ++ x.reqErrors) aspectRuns
                              ++ b.concatMap (x: x.emittedErrors ++ x.reqErrors) memberRuns
                              ++ b.concatLists (
                                h.mapAttrsToList (_: perRecv: b.concatLists (h.mapAttrsToList (_: x: x.errors) perRecv)) memo
                              );
                            rootSources = mkSources decl tree act memo peersByAsm tree.root { } [ ];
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
                                  fix = "declare `sinks.${x.elem.sink}` on an ancestor kind";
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
                    (
                      map (e: routeUpward decl tree act e.from.rup e) (
                        sinkForwardEmissions decl tree act activeRecvs st.memo peersByAsm
                      )
                    )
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
                buildPeersForAsm tree memberExports asm (b.filter (m: m.assemblyName == asmName) act.members)
              ) decl.assemblies
            )
        )
          (
            b.listToAttrs (
              map (mr: {
                name = mr.memberId;
                value = mr.exports;
              }) memberRuns
            )
          )
      )
        (b.concatMap (
          scObj:
          map (aKey: evalAspectAtScope decl tree act st.memo st.peersByAsm scObj aKey decl.aspects.${aKey}) (
            act.activeByScope.${scObj.id} or [ ]
          )
        ) tree.scopes)
        (map (evalMember decl tree act st.memo st.peersByAsm) act.members)
    );
in
{
  inherit route;
}
