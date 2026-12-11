# Cycle.js reactive middleware & interception algebra.
# Components are `sources -> sinks` in a lazy fixpoint. Middleware intercepts incoming `sources`
# (and `tree.select` responses) and outgoing `sinks` using refs, never strings.
self:
let
  b = builtins;
  h = self._core.helpers;

  id = x: x;

  isMiddleware = x: b.isAttrs x && (x.__yenMiddleware or false);

  mkMiddleware = spec: {
    __yenMiddleware = true;
    before = spec.before or id;
    after = spec.after or (_: sinks: sinks);
    boundary = spec.boundary or null;
    errors = spec.errors or [ ];
  };

  # A wrong argument never turns into a silent no-op: the middleware carries the error, and `apply`
  # emits it on the `errors` sink, so the fleet fails.
  failed =
    from: error: extra:
    mkMiddleware {
      errors = [ (h.errWith from error extra) ];
    };
  notSinkRef =
    from:
    failed from
      "`${from}` takes a sink ref (`yen.kinds.<k>.sinks.<s>`), never a string or another value"
      {
        code = "not-a-sink-ref";
        fix = "pass `yen.kinds.<kind>.sinks.<sink>`";
      };
  asMiddleware =
    from: x:
    if isMiddleware x then
      x
    else
      failed from "`${from}` takes middleware built by `yen.cycle`" {
        code = "not-middleware";
        fix = "build it with `yen.cycle.wrap`, `redirect`, `isolateSink`, or another `yen.cycle` combinator";
      };

  # Wrap a component `sources -> sinks` with `{ before ? s: s; after ? (sources: sinks: sinks); }`
  # Supports both 1-arg `after = sinks: ...` and 2-arg `after = sources: sinks: ...`?
  # Keep a single clean signature: `before :: sources -> sources`, `after :: sinks -> sinks`
  # (or `afterWith :: sources -> sinks -> sinks` when context is needed).
  wrap =
    spec:
    mkMiddleware {
      before = spec.before or id;
      after =
        spec.afterWith or (if spec ? after then (_: sinks: spec.after sinks) else (_: sinks: sinks));
      boundary = spec.boundary or null;
    };

  # Compose a list of middlewares `[ outer ... inner ]` (onion model):
  # `before` applies outer -> inner; `after` applies inner -> outer.
  composeTwo =
    outer: inner:
    mkMiddleware {
      before = s: inner.before (outer.before s);
      after = s: sinks: outer.after s (inner.after (outer.before s) sinks);
      errors = outer.errors ++ inner.errors;
      boundary =
        if outer.boundary == null then
          inner.boundary
        else if inner.boundary == null then
          outer.boundary
        else
          (
            ctx: elem:
            (innerOut: if innerOut == null then null else outer.boundary ctx innerOut) (inner.boundary ctx elem)
          );
    };

  empty = mkMiddleware { };

  compose = mws: b.foldl' composeTwo empty (map (asMiddleware "cycle.compose") (h.toList mws));

  # Apply a middleware to a Cycle component `sources -> sinks`; its errors land on the `errors` sink.
  apply =
    mw0: comp: sources:
    (
      mw:
      (
        sinks:
        if mw.errors == [ ] then
          sinks
        else
          sinks // { errors = h.toList (sinks.errors or [ ]) ++ mw.errors; }
      )
        (mw.after sources (comp (mw.before sources)))
    )
      (asMiddleware "cycle.apply" mw0);

  mkTree = select: {
    inherit select;
    instances = k: select { instances = k; };
    children = sel: select { children = sel; };
    descendants = sel: select { descendants = sel; };
    scopes = sel: select { scopes = sel; };
    scopesOf = r: select { scopesOf = r; };
    nearest = k: select { nearest = k; };
    holds = sel: select { holds = sel; };
    active = select { active = true; };
    graph = select { graph = true; };
  };

  # Intercept Tree Driver requests going OUT and `tree.select` responses coming IN.
  interceptTree =
    {
      onRequest ? id,
      onResponse ? (_: ans: ans),
    }:
    mkMiddleware {
      before =
        sources:
        (
          wrappedSelect:
          sources
          // {
            tree = (sources.tree or { }) // mkTree wrappedSelect;
          }
        )
          (req: onResponse req ((sources.tree.select or (_: null)) (onRequest req)));
    };

  # SinkRef identity + subtype compatibility matching (no bare `.name` collisions!).
  sinkKindMatch =
    subtypes: refKind: actualKind:
    b.elem actualKind (subtypes.${refKind} or [ refKind ]);

  declaredOf =
    sinkDeclared: sinkRef:
    (k: if sinkDeclared == null then k else sinkDeclared.${k}.${sinkRef.__sink.name} or k) (
      h.renderKind sinkRef.__sink.kind
    );

  matchesRefPair =
    subtypes: sinkDeclared: targetKind: targetDeclaredOn: ref: elemSinkRef:
    (
      refKind: refDecl:
      if h.isSinkRef elemSinkRef then
        (
          elemKind: elemDecl:
          sinkKindMatch subtypes refKind elemKind
          || sinkKindMatch subtypes refDecl elemDecl
          || (
            targetKind != null
            && sinkKindMatch subtypes elemKind targetKind
            && sinkKindMatch subtypes refKind targetKind
          )
        )
          (h.renderKind elemSinkRef.__sink.kind)
          (declaredOf sinkDeclared elemSinkRef)
      else if targetKind == null then
        true
      else
        sinkKindMatch subtypes refKind targetKind
        || (targetDeclaredOn != null && sinkKindMatch subtypes refDecl targetDeclaredOn)
    )
      (h.renderKind ref.__sink.kind)
      (declaredOf sinkDeclared ref);

  matchesAfterSink =
    sources: sinkRef: elemSinkRef:
    if h.isSinkRef elemSinkRef && elemSinkRef.__sink.name != sinkRef.__sink.name then
      false
    else if !(sources ? __yenSinkMeta) then
      true
    else
      (
        tInfo:
        if
          sources ? __yenInterceptDepth && (tInfo == null || tInfo.depth < sources.__yenInterceptDepth)
        then
          false
        else
          matchesRefPair sources.__yenSinkMeta.subtypes (sources.__yenSinkMeta.declared or null) (
            if tInfo == null then null else tInfo.kind
          ) (if tInfo == null then null else tInfo.declaredOn or null) sinkRef elemSinkRef
      )
        (sources.__yenSinkMeta.targets.${sinkRef.__sink.name} or null);

  matchesBoundaryElem =
    ctx: elem: ref:
    if elem.sink != ref.__sink.name then
      false
    else if !(ctx ? __subtypes) then
      true
    else
      matchesRefPair ctx.__subtypes (ctx.__sinkDeclared or null) (ctx.__targetKind or null
      ) (ctx.__targetDeclaredOn or null) ref (elem.sinkRef or null);

  # Intercept the incoming source of `sinkRef` (and `sources.sinks.<sink>`).
  isolateSource =
    sinkRef: transform:
    if !h.isSinkRef sinkRef then
      notSinkRef "cycle.isolateSource"
    else
      mkMiddleware {
        before =
          sources:
          sources
          // {
            ${sinkRef.__sink.name} = transform (sources.${sinkRef.__sink.name} or null);
            sinks = (sources.sinks or { }) // {
              ${sinkRef.__sink.name} = transform (sources.sinks.${sinkRef.__sink.name} or null);
            };
          };
      };

  # Transform every matching value emitted to `sinkRef` (handles single values, `__yenEmit`, and `yen.many`).
  isolateSinkItem =
    sources: sinkRef: transform: item:
    if b.isAttrs item && item ? __yenEmit && h.isSinkRef item.__yenEmit.sink then
      if matchesAfterSink sources sinkRef item.__yenEmit.sink then
        (
          v:
          if v == null then
            null
          else
            {
              __yenEmit = {
                sink = item.__yenEmit.sink;
                value = v;
              };
            }
        )
          (transform sources item.__yenEmit.value)
      else
        item
    else if matchesAfterSink sources sinkRef null then
      transform sources item
    else
      item;

  isolateSinkRaw =
    sources: sinkRef: transform: raw:
    if b.isAttrs raw && raw ? __yenMany then
      (kept: if kept == [ ] then null else h.many kept) (
        b.filter (x: x != null) (map (isolateSinkItem sources sinkRef transform) raw.__yenMany)
      )
    else
      isolateSinkItem sources sinkRef transform raw;

  # Symmetric sink isolation: works in BOTH `aspect.wrap` (`after`) and `kind.intercept` (`boundary`).
  isolateSink =
    sinkRef: transform:
    if !h.isSinkRef sinkRef then
      notSinkRef "cycle.isolateSink"
    else
      mkMiddleware {
        after =
          sources: sinks:
          if !(sinks ? ${sinkRef.__sink.name}) then
            sinks
          else
            (
              next:
              if next == null then
                b.removeAttrs sinks [ sinkRef.__sink.name ]
              else
                sinks // { ${sinkRef.__sink.name} = next; }
            )
              (isolateSinkRaw sources sinkRef transform sinks.${sinkRef.__sink.name});
        boundary =
          ctx: elem:
          if matchesBoundaryElem ctx elem sinkRef then
            (v: if v == null then null else elem // { value = v; }) (transform ctx elem.value)
          else
            elem;
      };

  # Redirect emissions from `fromSinkRef` to `toSinkRef` (transforming each matching value).
  mergeEmitVals =
    existing: added:
    if existing == null then
      added
    else
      h.many (
        (if b.isAttrs existing && existing ? __yenMany then existing.__yenMany else [ existing ])
        ++ (if b.isAttrs added && added ? __yenMany then added.__yenMany else [ added ])
      );

  redirect =
    fromSinkRef: toSinkRef: transform:
    if !h.isSinkRef fromSinkRef || !h.isSinkRef toSinkRef then
      notSinkRef "cycle.redirect"
    else
      mkMiddleware {
        after =
          sources: sinks:
          if !(sinks ? ${fromSinkRef.__sink.name}) then
            sinks
          else
            (
              res:
              (
                base:
                if res.moved == [ ] then
                  sinks
                else
                  base
                  // {
                    ${toSinkRef.__sink.name} = mergeEmitVals (base.${toSinkRef.__sink.name} or null) (
                      if b.length res.moved == 1 then b.head res.moved else h.many res.moved
                    );
                  }
              )
                (
                  if res.kept == [ ] then
                    b.removeAttrs sinks [ fromSinkRef.__sink.name ]
                  else
                    sinks
                    // {
                      ${fromSinkRef.__sink.name} = if b.length res.kept == 1 then b.head res.kept else h.many res.kept;
                    }
                )
            )
              (
                b.foldl'
                  (
                    acc: item:
                    if b.isAttrs item && item ? __yenEmit && h.isSinkRef item.__yenEmit.sink then
                      if matchesAfterSink sources fromSinkRef item.__yenEmit.sink then
                        acc
                        // {
                          moved = acc.moved ++ [
                            {
                              __yenEmit = {
                                sink = toSinkRef;
                                value = transform sources item.__yenEmit.value;
                              };
                            }
                          ];
                        }
                      else
                        acc // { kept = acc.kept ++ [ item ]; }
                    else if matchesAfterSink sources fromSinkRef null then
                      acc // { moved = acc.moved ++ [ (transform sources item) ]; }
                    else
                      acc // { kept = acc.kept ++ [ item ]; }
                  )
                  {
                    kept = [ ];
                    moved = [ ];
                  }
                  (
                    (raw: if b.isAttrs raw && raw ? __yenMany then raw.__yenMany else [ raw ])
                      sinks.${fromSinkRef.__sink.name}
                  )
              );
        boundary =
          ctx: elem:
          if matchesBoundaryElem ctx elem fromSinkRef then
            elem
            // {
              sink = toSinkRef.__sink.name;
              sinkRef = toSinkRef;
              value = transform ctx elem.value;
            }
          else
            elem;
      };

  # Drop emissions on `sinkRef` matching predicate `pred sources val` (keep when `pred` is true).
  filterSink =
    sinkRef: pred:
    if !h.isSinkRef sinkRef then
      notSinkRef "cycle.filterSink"
    else
      isolateSink sinkRef (sources: val: if pred sources val then val else null);

  # Kind-boundary wall interceptor: stops all upward sink elements crossing this kind
  # EXCEPT sinks explicitly listed by SinkRef in `allowSinkRefs`.
  wall =
    allowSinkRefs:
    if !b.all h.isSinkRef (h.toList allowSinkRefs) then
      notSinkRef "cycle.wall"
    else
      (
        allowedRefs:
        mkMiddleware {
          boundary = ctx: elem: if b.any (matchesBoundaryElem ctx elem) allowedRefs then elem else null;
        }
      )
        (h.toList allowSinkRefs);

  # Kind-boundary block interceptor: drops ONLY listed SinkRefs crossing this kind,
  # letting all other sinks (including open-world custom sinks) pass upward.
  block =
    denySinkRefs:
    if !b.all h.isSinkRef (h.toList denySinkRefs) then
      notSinkRef "cycle.block"
    else
      (
        deniedRefs:
        mkMiddleware {
          boundary = ctx: elem: if b.any (matchesBoundaryElem ctx elem) deniedRefs then null else elem;
        }
      )
        (h.toList denySinkRefs);

  # Transform/remap ANY upward sink element crossing a kind boundary (`{ sink; from; aspect; origin; value; } -> elem | null`).
  onBoundary =
    fn:
    mkMiddleware {
      boundary = fn;
    };
in
{
  inherit
    isMiddleware
    empty
    wrap
    compose
    apply
    mkTree
    interceptTree
    isolateSource
    isolateSink
    redirect
    filterSink
    wall
    block
    onBoundary
    ;
}
