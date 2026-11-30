# Cycle.js reactive middleware & interception algebra.
# Components are `sources -> sinks` in a lazy fixpoint. Middleware intercepts incoming `sources`
# (and `tree.select` responses) and outgoing `sinks` (and `tree` requests) using refs, never strings.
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

  compose = mws: b.foldl' composeTwo empty (h.toList mws);

  # Apply a middleware to a Cycle component `sources -> sinks`.
  apply =
    mw: comp: sources:
    mw.after sources (comp (mw.before sources));

  # Intercept Tree Driver requests going OUT and `tree.select` responses coming IN.
  interceptTree =
    {
      onRequest ? id,
      onResponse ? (_: ans: ans),
    }:
    mkMiddleware {
      before =
        sources:
        sources
        // {
          tree = (sources.tree or { }) // {
            select = req: onResponse req ((sources.tree.select or (_: null)) (onRequest req));
          };
        };
      after =
        _: sinks: if sinks ? tree then sinks // { tree = map onRequest (h.toList sinks.tree); } else sinks;
    };

  # Intercept the incoming source of `sinkRef` (and `sources.sinks.<sink>`). Only a SinkRef names a sink:
  # any other value leaves the sources unchanged, like `isolateSink` and `redirect`.
  isolateSource =
    sinkRef: transform:
    mkMiddleware {
      before =
        sources:
        if h.isSinkRef sinkRef then
          sources
          // {
            ${sinkRef.__sink.name} = transform (sources.${sinkRef.__sink.name} or null);
            sinks = (sources.sinks or { }) // {
              ${sinkRef.__sink.name} = transform (sources.sinks.${sinkRef.__sink.name} or null);
            };
          }
        else
          sources;
    };

  # Transform every value emitted to `sinkRef` (handles single values and `yen.many`).
  mapMany =
    fn: raw:
    if b.isAttrs raw && raw ? __yenMany then
      h.many (b.filter (x: x != null) (map fn raw.__yenMany))
    else
      fn raw;

  isolateSink =
    sinkRef: transform:
    mkMiddleware {
      after =
        sources: sinks:
        if !(h.isSinkRef sinkRef) || !(sinks ? ${sinkRef.__sink.name}) then
          sinks
        else
          sinks // { ${sinkRef.__sink.name} = mapMany (transform sources) sinks.${sinkRef.__sink.name}; };
    };

  # Redirect emissions from `fromSinkRef` to `toSinkRef` (transforming each value).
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
    mkMiddleware {
      after =
        sources: sinks:
        if
          !(h.isSinkRef fromSinkRef) || !(h.isSinkRef toSinkRef) || !(sinks ? ${fromSinkRef.__sink.name})
        then
          sinks
        else
          b.removeAttrs sinks [ fromSinkRef.__sink.name ]
          // {
            ${toSinkRef.__sink.name} = mergeEmitVals (sinks.${toSinkRef.__sink.name} or null) (
              mapMany (transform sources) sinks.${fromSinkRef.__sink.name}
            );
          };
      boundary =
        ctx: elem:
        if h.isSinkRef fromSinkRef && h.isSinkRef toSinkRef && elem.sink == fromSinkRef.__sink.name then
          elem
          // {
            sink = toSinkRef.__sink.name;
            value = transform ctx elem.value;
          }
        else
          elem;
    };

  # Drop emissions on `sinkRef` matching predicate `pred sources val` (keep when `pred` is true).
  filterSink =
    sinkRef: pred: isolateSink sinkRef (sources: val: if pred sources val then val else null);

  # Kind-boundary wall interceptor: stops all upward sink elements crossing this kind
  # EXCEPT sinks explicitly listed by SinkRef in `allowSinkRefs`.
  wall =
    allowSinkRefs:
    (
      allowedNames:
      mkMiddleware {
        boundary = _: elem: if b.elem elem.sink allowedNames then elem else null;
      }
    )
      (map (r: if h.isSinkRef r then r.__sink.name else "") (h.toList allowSinkRefs));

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
    interceptTree
    isolateSource
    isolateSink
    redirect
    filterSink
    wall
    onBoundary
    ;
}
