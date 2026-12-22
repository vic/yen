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
  s = self._core.select;
  r = self._core.reduce;
  c = self._core.cycle;
  d = self._core.datalog;
  sc = self._core.select_compile;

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
  matcherOf =
    decl: tree: act: ast:
    if ast.__sel == "bool" then
      _: ast.val
    else if ast.__sel == "kind" then
      (kinds: scope: b.elem scope.kindKey kinds) (
        decl.subtypes.${h.renderKind ast.kind} or [ (h.renderKind ast.kind) ]
      )
    else if ast.__sel == "instance" then
      scope: scope.kindKey == h.renderKind ast.kind && scope.name == ast.name
    else if ast.__sel == "aspect" then
      holdsOn act.solved "has:aspect:${h.renderKind ast.path}"
    else if ast.__sel == "kitRole" then
      holdsOn act.solved "has:krole:${ast.kit}:${ast.role}"
    else if ast.__sel == "assemblyRole" then
      holdsOn act.solved "has:arole:${ast.assembly}:${ast.role}"
    else if ast.__sel == "rel" then
      holdsOn act.solved ast.rel
    else
      (
        compiled:
        holdsOn (d.solve {
          ext = b.mapAttrs (
            _: fn: ts:
            fn (tree.scopeView.${b.head ts} or (b.head ts)) == true
          ) compiled.exts;
          inherit (act.model) edb;
          facts = [ ];
        } compiled.rules) "__q"
      )
        (sc.compile "q" [ "__q" ] ast);

  holdsOn =
    solved: rel: scope:
    solved.model.holds [
      rel
      scope.id
    ];
  scopesMatching =
    decl: tree: act: sel:
    b.filter (matcherOf decl tree act (s.toAst sel));

  answerTreeReq =
    decl: tree: act: scope: q:
    if q ? nearest && h.isKindRef q.nearest then
      (found: if found == null then null else tree.scopeView.${found.id}) (
        h.first (
          anc:
          b.elem anc.kindKey (
            decl.subtypes.${h.renderKind q.nearest.__kind} or [ (h.renderKind q.nearest.__kind) ]
          )
        ) scope.rup
      )
    else if q ? parent then
      if scope.parent == null then null else tree.scopeView.${scope.parent.id}
    else if q ? children then
      map (c: tree.scopeView.${c.id}) (scopesMatching decl tree act q.children scope.children)
    else if q ? descendants then
      map (c: tree.scopeView.${c.id}) (scopesMatching decl tree act q.descendants scope.descendants)
    else if q ? scopesOf && h.isInstRef q.scopesOf then
      map (scObj: tree.scopeView.${scObj.id}) (
        tree.byInst.${h.renderKind q.scopesOf.__inst.kind}.${q.scopesOf.__inst.name} or [ ]
      )
    else if q ? holds then
      matcherOf decl tree act (s.toAst q.holds) scope
    else if q ? active then
      map (x: x.aKey) (act.activeAt.${scope.id} or [ ])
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
      map (scObj: tree.scopeView.${scObj.id}) (scopesMatching decl tree act q.scopes tree.scopes)
    else if q ? graph then
      {
        scopes = map (scObj: tree.scopeView.${scObj.id}) tree.scopes;
        instances = tree.instData;
        inherit (act) active;
      }
    else
      null;

  # ── One context per scope, shared by every component that runs there ──
  # Each part is built from the part of the parent scope, so a scope pays only for its own kind:
  # `receivers`: sink -> the nearest scope at or above that takes it
  # `kindArgs`:  kind leaf -> the view of the nearest scope of that kind
  # `mws`:       ancestor kind `intercept` middlewares, outer to inner
  # `isWalled`:  some kind at or above has a boundary, so routing walks scope by scope
  contextOf =
    cx: scope: above:
    (
      info: up:
      (at: at // { sources = sourcesOf cx scope at; }) {
        receivers = up.receivers // b.mapAttrs (_: _: scope) (ownSinks scope info);
        kindArgs = up.kindArgs // b.mapAttrs (_: _: cx.tree.scopeView.${scope.id}) info.leaves;
        mws = up.mws ++ map (scopeMwAtDepth scope.depth) info.mws;
        isWalled = up.isWalled || info.boundary != null;
        middleware = c.compose (up.mws ++ map (scopeMwAtDepth scope.depth) info.mws) // {
          errors = [ ];
        };
      }
    )
      cx.kinds.${scope.kindKey}
      (
        if above == null then
          {
            receivers = { };
            kindArgs = { };
            mws = [ ];
            isWalled = false;
          }
        else
          above
      );

  kindInfo =
    decl: solved: kKey: kd:
    (gates: {
      inherit gates;
      open = b.removeAttrs kd.sinks (b.attrNames gates);
      leaves = b.listToAttrs (
        map (super: {
          name = b.elemAt decl.kinds.${super}.path (b.length decl.kinds.${super}.path - 1);
          value = null;
        }) (decl.supertypes.${kKey} or [ kKey ])
      );
      mws = b.filter c.isMiddleware kd.intercept;
      inherit (c.compose kd.intercept) boundary;
      # sink -> its forwards, for the sinks that have one
      forwards = b.mapAttrs (forwardsOf solved kKey) (
        h.filterAttrs (_: sDecl: sDecl ? into || sDecl ? intoParent) kd.sinks
      );
    })
      (
        b.mapAttrs (sn: _: gateOf solved "sinkAt:${kKey}:${sn}") (
          h.filterAttrs (_: sDecl: sDecl ? at) kd.sinks
        )
      );

  # The scopes where a solved selector holds, by the key of the scope id.
  gateOf = solved: rel: solved.db.${rel}.unary or { };
  keyOf = scope: b.toJSON scope.id;

  # The sinks that a scope takes: a sink with `at` only where its selector holds.
  ownSinks =
    scope: info:
    if info.gates == { } then
      info.open
    else
      (
        key:
        info.open
        // b.removeAttrs info.gates (b.filter (sn: !(info.gates.${sn} ? ${key})) (b.attrNames info.gates))
      )
        (keyOf scope);

  emptyValForSink = sinkDecl: ((sinkDecl.reduce or r.list) [ ]).value;

  # The value of a sink as a source: the reduced value at its receiver, or the empty reduction.
  sinkSource =
    cx: at: sn: _:
    if !(at.receivers ? ${sn}) then
      null
    else if (cx.memo.${sn} or { }) ? ${at.receivers.${sn}.id} then
      cx.memo.${sn}.${at.receivers.${sn}.id}.value
    else
      emptyValForSink cx.decl.kinds.${at.receivers.${sn}.kindKey}.sinks.${sn};

  # The sources of every component at a scope, without its own `settings` and role arguments.
  sourcesOf =
    cx: scope: at:
    (
      view: sinks:
      at.kindArgs
      // sinks
      // {
        scope = view;
        self = view;
        parent = if scope.parent == null then null else cx.tree.scopeView.${scope.parent.id};
        inherit sinks;
        tree = c.mkTree (q: if knownReq q then answerTreeReq cx.decl cx.tree cx.act scope q else null);
        __yenSinkMeta = {
          inherit (cx.decl) subtypes;
          declared = cx.decl.sinkDeclared;
          kindArgKeys = at.kindArgs;
          targets = b.mapAttrs (
            sn: _:
            if at.receivers ? ${sn} then
              {
                kind = at.receivers.${sn}.kindKey;
                declaredOn = cx.decl.sinkDeclared.${at.receivers.${sn}.kindKey}.${sn} or at.receivers.${sn}.kindKey;
                inherit (at.receivers.${sn}) depth;
              }
            else
              null
          ) cx.sinkSet;
        };
      }
    )
      cx.tree.scopeView.${scope.id}
      (b.mapAttrs (sinkSource cx at) cx.sinkSet);

  # Ancestor kind-level `intercept` middlewares apply outer-to-inner to Cycle components:
  # - Non-boundary middlewares (`interceptTree`, `isolateSource`, `wrap`) always run via `before`/`after`.
  # - Boundary-capable middlewares (`isolateSink`, `filterSink`, `redirect`) run in `after` ONLY when the
  #   emission's receiver is at or below `anc.depth` (otherwise they run once in `routeUpward`).
  # - Pure boundary middlewares (`wall`, `block`, `onBoundary`) have no-op `after` and run in `routeUpward`.
  scopeMwAtDepth =
    depth: mw:
    if mw.boundary == null then
      mw
    else
      mw
      // {
        after = sources: sinks: mw.after (sources // { __yenInterceptDepth = depth; }) sinks;
      };

  # ── Boundary interception (`wall` / `passUp` / `intercept`) ──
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

  # The receiver of an element, found scope by scope when a kind boundary is on the way.
  route1 =
    cx: elem:
    if cx.at.${elem.from.id}.isWalled then
      routeUpward cx elem.from.rup elem
    else
      {
        receiver = cx.at.${elem.from.id}.receivers.${elem.sink} or null;
        inherit elem;
        blocked = false;
      };

  routeUpward =
    cx: rup: elem:
    if
      rup == [ ] || (cx.at.${(b.head rup).id}.receivers.${elem.sink}.id or null) == (b.head rup).id
    then
      {
        receiver = if rup == [ ] then null else b.head rup;
        inherit elem;
        blocked = false;
      }
    else
      (
        cur: boundary:
        if boundary == null then
          routeUpward cx (b.tail rup) elem
        else
          (
            next:
            if next == null then
              {
                receiver = null;
                inherit elem;
                blocked = true;
              }
            else
              routeUpward cx (b.tail rup) next
          )
            (
              (
                target:
                boundaryStep boundary (
                  cx.at.${cur.id}.kindArgs
                  // {
                    scope = cx.tree.scopeView.${cur.id};
                    __targetKind = if target == null then null else target.kindKey;
                    __targetDeclaredOn =
                      if target == null then
                        null
                      else
                        cx.decl.sinkDeclared.${target.kindKey}.${elem.sink} or target.kindKey;
                    __subtypes = cx.decl.subtypes;
                    __sinkDeclared = cx.decl.sinkDeclared;
                  }
                ) elem
              )
                (if cur.parent == null then null else cx.at.${cur.parent.id}.receivers.${elem.sink} or null)
            )
      )
        (b.head rup)
        cx.kinds.${(b.head rup).kindKey}.boundary;

  # ── Collision-free partial arg filling (preserves unknown args like `config`, `pkgs`, `lib` for evalModules!) ──
  evalModReserved = [
    "pkgs"
    "lib"
    "config"
    "options"
    "modulesPath"
  ];

  # `reserved`: the sinks named like an evalModules argument; a module gets that argument, not the sink.
  fill =
    reserved: isRaw: sources: val:
    if val ? __yenLit then
      val.__yenLit
    else if isRaw || !(h.isCallable val) then
      val
    else
      fillArgs (
        if reserved == [ ] then
          sources
        else
          b.removeAttrs sources (
            b.filter (
              k:
              (sources.__yenSinkMeta.targets or { }) ? ${k}
              && !((sources.__yenSinkMeta.kindArgKeys or { }) ? ${k})
            ) reserved
          )
      ) val (h.fnArgs val);

  fillArgs =
    sources: val: args:
    if args == { } then
      val sources
    else
      (
        given: unknown:
        if unknown == { } then
          val given
        else if given == { } then
          if b.isFunction val || val ? __functionArgs then val else val // { __functionArgs = args; }
        else
          {
            __functor = _: extra: val (given // extra);
            __functionArgs = unknown;
          }
      )
        (b.intersectAttrs args sources)
        (b.removeAttrs args (b.attrNames (b.intersectAttrs args sources)));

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
  # kind `intercept` errors are reported once, by `validateKind`; `wrap` errors land on `errors` here
  runComponent =
    at: wraps: sources: comp:
    if at.mws == [ ] && wraps == [ ] then
      expandCompEmits (comp sources)
    else
      c.apply (c.compose ([ at.middleware ] ++ wraps)) (src: expandCompEmits (comp src)) sources;

  errorAt =
    scopeId: item:
    if b.isAttrs item then
      h.errWith scopeId (item.error or "error") (b.removeAttrs item [ "from" ])
    else
      h.err scopeId (toString item);
  emittedErrors = scopeId: run: map (errorAt scopeId) (h.toList (run.errors or [ ]));

  # The emission records of the runs of one aspect or role. `meta`: { from; aspect; aspectRef; origin; }.
  emissionsOf =
    meta: runs:
    b.concatLists (
      b.genList (
        fileIdx:
        (
          run:
          b.concatMap
            (
              sink:
              if sink == "emit" then
                b.concatMap (unpackEmission (
                  meta
                  // {
                    sink = "";
                    inherit fileIdx;
                    multiIdx = 0;
                  }
                )) (h.toList run.emit)
              else
                [
                  (
                    meta
                    // {
                      inherit sink fileIdx;
                      multiIdx = 0;
                      value = run.${sink};
                    }
                  )
                ]
            )
            (
              b.attrNames (
                b.removeAttrs run [
                  "errors"
                  "exports"
                ]
              )
            )
        )
          (attrsOr (b.elemAt runs fileIdx))
      ) (b.length runs)
    );
  attrsOr = x: if b.isAttrs x then x else { };

  # A sink with `raw = true` takes functions as they are.
  isRawAt =
    cx: at: sn:
    cx.rawSinks ? ${sn}
    && at.receivers ? ${sn}
    && cx.decl.kinds.${at.receivers.${sn}.kindKey}.sinks.${sn}.raw or false;

  # Convert a declarative aspect + its `cycle` functions into unified sink/error emissions at `scope`.
  runAspect =
    cx: scope: aKey:
    (
      asp: at: sources:
      (runs: {
        emissions = emissionsOf {
          from = scope;
          aspect = aKey;
          aspectRef = asp.ref;
          origin = "aspect:${aKey}";
        } runs;
        errors = b.concatMap (emittedErrors scope.id) runs;
      })
        (
          # Declarative sinks + `emit` + `errors` wrapped as a Cycle component so `wrap` & `intercept` apply uniformly!
          [ (runComponent at asp.wraps sources (declaredSinks cx at aKey asp)) ]
          ++ map (cy: runComponent at asp.wraps sources cy.fn) asp.cycles
        )
    )
      cx.decl.aspects.${aKey}
      cx.at.${scope.id}
      (cx.at.${scope.id}.sources // { settings = cx.act.settings.${aKey}.${scope.id} or { }; });

  declaredSinks =
    cx: at: aKey: asp: sources:
    b.mapAttrs (
      sn: items:
      if b.length items == 1 then
        fill cx.reserved (isRawAt cx at sn) sources (b.head items).value
      else
        h.many (map (item: fill cx.reserved (isRawAt cx at sn) sources item.value) items)
    ) cx.bySink.${aKey}
    // (
      if asp.emits == [ ] then
        { }
      else
        { emit = map (e: fill cx.reserved false sources e.value) asp.emits; }
    )
    // (
      if asp.errorsElems == [ ] then
        { }
      else
        { errors = b.concatMap (e: h.toList (fill cx.reserved false sources e.value)) asp.errorsElems; }
    );

  # Evaluate one assembly role binding directly on real scope `S` (role sinks, `emit`, `cycle`, `errors`, `exports`)!
  runRole =
    cx: bnd:
    (
      role: at: sources: from:
      (
        runs:
        (exports: {
          inherit (bnd) assemblyName roleName;
          inherit exports;
          scopeId = bnd.scope.id;
          emissions = emissionsOf {
            from = bnd.scope;
            aspect = "arole:${bnd.assemblyName}:${bnd.roleName}";
            aspectRef = bnd.asmRoleRef;
            origin = from;
          } runs;
          errors =
            exportErrors cx.decl.subtypes from bnd exports ++ b.concatMap (emittedErrors bnd.scope.id) runs;
        })
          (b.foldl' (acc: run: acc // attrsOr (run.exports or null)) { } runs)
      )
        (
          map (runComponent at (h.toList (role.wrap or [ ])) sources) (
            [ (roleSinks cx at role) ] ++ h.optional (role ? cycle) role.cycle
          )
        )
    )
      bnd.roleDecl
      cx.at.${bnd.scope.id}
      (
        cx.at.${bnd.scope.id}.sources
        // {
          settings = bnd.roleSettings;
          assembly = bnd.assemblyRef;
          role = bnd.roleRef;
          peers = cx.peers.${bnd.assemblyName} or { };
          inherit (bnd) slots;
        }
      )
      "assembly:${bnd.assemblyName}.${bnd.roleName}";

  roleSinks =
    cx: at: role: sources:
    b.mapAttrs (sn: _: fill cx.reserved (isRawAt cx at sn) sources role.${sn}) (
      b.intersectAttrs cx.sinkSet role
    )
    // (
      if role ? errors then { errors = h.toList (fill cx.reserved false sources role.errors); } else { }
    )
    //
      (
        emitted:
        if emitted ? __yenEmit || emitted ? __yenMany || b.isList emitted then
          { emit = emitted; }
        else
          attrsOr emitted
      )
        (if role ? emit then fill cx.reserved false sources role.emit else null);

  exportErrors =
    subtypes: from: bnd: exports:
    b.concatLists (
      h.mapAttrsToList (
        ek: eType:
        if exports ? ${ek} then
          t.checkWith subtypes from [
            "exports"
            ek
          ] eType exports.${ek}
        else if (t.toType eType).hasDefault then
          [ ]
        else
          [
            (h.errWith from "missing required export `${ek}`" {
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
    );

  # ── Build assembly-isolated `peers.<role>.{ all, one, maybe }` ──
  peerError = asm: role: want: got: {
    scope = null;
    self = null;
    settings = { };
    exports = { };
    __peerCardinalityErr = {
      assembly = asm.name;
      inherit role want got;
    };
  };

  peersOf =
    cx: asm: bindings:
    (
      byRole:
      b.mapAttrs (
        role: _:
        (entries: {
          all = entries;
          one = if b.length entries == 1 then b.head entries else peerError asm role 1 (b.length entries);
          maybe =
            if entries == [ ] then
              null
            else if b.length entries == 1 then
              b.head entries
            else
              peerError asm role "0..1" (b.length entries);
        })
          (
            map (bnd: {
              scope = cx.tree.scopeView.${bnd.scope.id};
              self = cx.tree.scopeView.${bnd.scope.id};
              settings = bnd.roleSettings;
              exports = cx.exports.${asm.name}.${role}.${bnd.scope.id} or { };
            }) (byRole.${role} or [ ])
          )
      ) asm.roles
    )
      (b.groupBy (bnd: bnd.roleName) bindings);

  # ── Sink forwarding (`into` and `intoParent`) ──
  # Every forward of one sink: { target; isParent; spec; gate; }, compiled once per kind.
  # `gate` is null when the forward has no `at`.
  forwardsOf =
    solved: kKey: sn: sDecl:
    b.concatMap
      (
        dir:
        h.mapAttrsToList (target: spec: {
          inherit target spec;
          isParent = dir == "intoParent";
          gate =
            if spec ? at && h.isForwardSpec spec then
              gateOf solved "sinkIntoAt:${kKey}:${sn}:${dir}:${target}"
            else
              null;
        }) (attrsOr (sDecl.${dir} or null))
      )
      [
        "into"
        "intoParent"
      ];
  forwardsAt =
    cx: node:
    (
      forwards:
      if b.all (fwd: fwd.gate == null) forwards then
        forwards
      else
        (key: b.filter (fwd: fwd.gate == null || fwd.gate ? ${key}) forwards) (keyOf node.scope)
    )
      (cx.kinds.${node.scope.kindKey}.forwards.${node.sink} or [ ]);

  # Static reachability of active `(sink, receiver)` pairs so a forward ONLY fires on a non-empty sink!
  forwardTargets =
    cx: node:
    b.concatMap (
      fwd:
      (
        recv:
        if recv == null then
          [ ]
        else
          [
            {
              key = "${fwd.target}@${recv.id}";
              sink = fwd.target;
              scope = recv;
            }
          ]
      )
        (
          cx.at.${
            if fwd.isParent && node.scope.parent != null then node.scope.parent.id else node.scope.id
          }.receivers.${fwd.target} or null
        )
    ) (forwardsAt cx node);

  activeReceivers =
    cx: routed:
    b.genericClosure {
      startSet = map (x: {
        key = "${x.elem.sink}@${x.receiver.id}";
        inherit (x.elem) sink;
        scope = x.receiver;
      }) (b.filter (x: x.receiver != null) routed);
      operator = forwardTargets cx;
    };

  runForward =
    cx: node: fwd:
    (
      isSpec: scope: at:
      (run: {
        emissions = [
          {
            sink = fwd.target;
            from = if fwd.isParent && scope.parent != null then scope.parent else scope;
            forwardFrom = scope.id;
            fromSink = node.sink;
            aspect = "sink:${scope.kindKey}.${node.sink}";
            aspectRef = {
              __sink = {
                inherit (scope) kind;
                name = node.sink;
              };
              _key = "sink:${scope.kindKey}:${node.sink}";
              name = node.sink;
            };
            origin = "sink:${scope.kindKey}.${node.sink}->${fwd.target}";
            fileIdx = 0;
            multiIdx = 0;
            isForward = true;
            value = run.${fwd.target} or null;
          }
        ];
        errors = emittedErrors scope.id run;
      })
        (
          runComponent at (if isSpec then h.toList (fwd.spec.wrap or [ ]) else [ ]) (
            at.sources // { settings = { }; }
          ) (forwarded cx node.sink fwd.target (if isSpec then fwd.spec.emit else fwd.spec))
        )
    )
      (h.isForwardSpec fwd.spec)
      node.scope
      cx.at.${node.scope.id};

  # The result of a forward is the value of the target sink, unless it names sinks itself.
  forwarded =
    cx: sink: target: spec: sources:
    (
      res:
      if
        h.isPlainAttrs res
        && (
          (
            res ? emit && b.any (ev: ev ? __yenEmit && h.isSinkRef ev.__yenEmit.sink) (flattenEmitVal res.emit)
          )
          || (res ? ${target} && (res ? errors || res ? emit))
        )
      then
        res
      else
        { ${target} = res; }
    )
      (fill (b.filter (k: k != sink) cx.reserved) false sources spec);

  # Forwards run per sink in declaration order, then per scope in tree order.
  runForwards =
    cx: nodes:
    (
      bySink:
      b.concatMap (
        sink:
        b.concatMap (node: map (runForward cx node) (forwardsAt cx node)) (inTreeOrder cx bySink.${sink})
      ) (b.filter (sink: bySink ? ${sink}) cx.decl.allSinkNames)
    )
      (
        b.groupBy (node: node.sink) (
          b.filter (node: cx.kinds.${node.scope.kindKey}.forwards ? ${node.sink}) nodes
        )
      );

  inTreeOrder =
    cx: nodes:
    if b.length nodes < 2 then
      nodes
    else
      map (key: b.elemAt nodes (b.elemAt key 1)) (
        b.sort b.lessThan (
          b.genList (i: [
            cx.rank.${(b.elemAt nodes i).scope.id}
            i
          ]) (b.length nodes)
        )
      );

  # ── Structural dedup key & reduction at each `(sinkName, receiver)` ──
  dedupKey =
    x:
    if x.elem.isForward or false then
      "fwd:${x.elem.fromSink}@${x.elem.forwardFrom}->${x.elem.sink}@${x.receiver.id}#${toString x.elem.multiIdx}"
    else
      "dir:${x.elem.aspect}#${toString x.elem.fileIdx}#${toString x.elem.multiIdx}@${x.elem.from.id}->${x.elem.sink}@${x.receiver.id}";

  expandRouted = b.concatMap (
    x:
    if x.elem.value == null || x.elem.value ? __yenMany || x.elem.value ? __yenEmit then
      map (elem: x // { inherit elem; }) (unpackEmission x.elem x.elem.value)
    else
      [ x ]
  );

  reduceReceiver =
    decl: sn: recv: routed:
    (
      sDecl: elements:
      (red: {
        inherit (red) value;
        inherit elements;
        errors =
          (
            if sDecl ? of then
              b.concatMap (
                x:
                t.checkWith decl.subtypes "${x.elem.origin}@${x.elem.forwardFrom or x.elem.from.id}" [
                  sn
                ] sDecl.of x.elem.value
              ) elements
            else
              [ ]
          )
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
            }) elements
          )
        )
    )
      decl.kinds.${recv.kindKey}.sinks.${sn}
      ((xs: if b.length xs < 2 then xs else h.uniqBy dedupKey xs) (expandRouted routed));

  # An element that no scope takes: an unknown sink, or a sink without a receiver above.
  orphanErrors =
    decl: x:
    if x.blocked || x.elem.value == null then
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
    else if b.any (kd: kd.sinks.${x.elem.sink}.allowOrphan or false) (b.attrValues decl.kinds) then
      [ ]
    else
      [
        (h.errWith x.elem.origin
          "orphan emission to sink `${x.elem.sink}` from `${x.elem.from.id}` (no receiver above)"
          {
            code = "orphan-sink";
            sink = x.elem.sink;
            from = x.elem.from.id;
            fix = "declare `sinks.${x.elem.sink}` on an ancestor kind or set `allowOrphan = true`";
          }
        )
      ];

  exportsBy = b.foldl' (
    acc: run:
    acc
    // {
      ${run.assemblyName} = (acc.${run.assemblyName} or { }) // {
        ${run.roleName} = (acc.${run.assemblyName}.${run.roleName} or { }) // {
          ${run.scopeId} = run.exports;
        };
      };
    }
  ) { };

  # ── Main Stage 5 reactive fixpoint runner ──
  # What routing knows before any component runs.
  staticOf =
    decl: tree: act:
    (sinkSet: {
      inherit tree act sinkSet;
      decl = decl // {
        sinkDeclared = b.mapAttrs (
          kKey: kd: b.mapAttrs (_: sDecl: sDecl.declaredOn or kKey) kd.sinks
        ) decl.kinds;
      };
      kinds = b.mapAttrs (kindInfo decl act.solved) decl.kinds;
      bySink = b.mapAttrs (_: asp: b.groupBy (x: x.sink) asp.sinks) decl.aspects;
      rawSinks = h.keySet (
        b.filter (sn: b.any (kd: kd.sinks.${sn}.raw or false) (b.attrValues decl.kinds)) decl.allSinkNames
      );
      reserved = b.filter (k: sinkSet ? ${k}) evalModReserved;
      rank = b.listToAttrs (
        b.genList (i: {
          name = (b.elemAt tree.scopes i).id;
          value = i;
        }) (b.length tree.scopes)
      );
    })
      (h.keySet decl.allSinkNames);

  route =
    decl: tree: act:
    (
      static:
      h.fix (
        st:
        (
          cx:
          (
            aspectRuns: roleRuns:
            (
              direct:
              (
                forwardRuns:
                (
                  routed:
                  (bySink: {
                    at = tree.inheritDown (contextOf cx);
                    peersByAsm = b.mapAttrs (name: asm: peersOf cx asm (cx.bindings.${name} or [ ])) decl.assemblies;
                    memberExports = exportsBy roleRuns;
                    memo = b.mapAttrs (
                      sn: _:
                      b.mapAttrs (recvId: reduceReceiver cx.decl sn act.byId.${recvId}) (
                        b.groupBy (x: x.receiver.id) (bySink.${sn} or [ ])
                      )
                    ) cx.sinkSet;
                    reduced = b.mapAttrs (_: b.mapAttrs (_: x: x.value)) st.memo;
                    edges = map (x: {
                      inherit (x.elem)
                        sink
                        aspect
                        aspectRef
                        origin
                        ;
                      from = x.elem.forwardFrom or x.elem.from.id;
                      to = x.receiver.id;
                      isForward = x.elem.isForward or false;
                    }) routed.right;
                    routeErrors =
                      b.concatMap (orphanErrors cx.decl) routed.wrong
                      ++ b.concatMap (run: run.errors) (aspectRuns ++ roleRuns ++ forwardRuns)
                      ++ b.concatMap (perRecv: b.concatMap (x: x.errors) (b.attrValues perRecv)) (b.attrValues st.memo);
                    rootSources = cx.at.${tree.root.id}.sources // {
                      settings = { };
                    };
                  })
                    (b.groupBy (x: x.elem.sink) routed.right)
                )
                  (
                    b.partition (x: x.receiver != null) (
                      direct ++ map (route1 cx) (b.concatMap (run: run.emissions) forwardRuns)
                    )
                  )
              )
                (runForwards cx (activeReceivers cx direct))
            )
              (map (route1 cx) (b.concatMap (run: run.emissions) (aspectRuns ++ roleRuns)))
          )
            (b.concatMap (
              scope: map (x: runAspect cx scope x.aKey) (act.activeAt.${scope.id} or [ ])
            ) tree.scopes)
            (map (runRole cx) act.memberBindings)
        )
          (
            static
            // {
              inherit (st) memo at;
              peers = st.peersByAsm;
              exports = st.memberExports;
              bindings = b.groupBy (bnd: bnd.assemblyName) act.memberBindings;
            }
          )
      )
    )
      (staticOf decl tree act);
in
{
  inherit route;
}
