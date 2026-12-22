# Shared core helpers: single canonical copy of collection, ref, error, suggestion, and data helpers.
_:
let
  b = builtins;

  # ── lists & attrsets ──
  toList = x: if b.isList x then x else [ x ];
  optional = cond: x: if cond then [ x ] else [ ];
  optionals = cond: xs: if cond then xs else [ ];
  first =
    p: xs:
    b.foldl' (
      acc: x:
      if acc != null then
        acc
      else if p x then
        x
      else
        null
    ) null xs;
  reverse = xs: b.genList (i: b.elemAt xs (b.length xs - 1 - i)) (b.length xs);
  genAttrs =
    ks: f:
    b.listToAttrs (
      map (name: {
        inherit name;
        value = f name;
      }) ks
    );
  keySet =
    ks:
    b.listToAttrs (
      map (name: {
        inherit name;
        value = true;
      }) ks
    );
  # `attrNames` and `attrValues` answer in name order.
  names = b.attrNames;
  getAt = path: m: b.foldl' (acc: k: acc.${k} or null) m path;
  mapAttrsToList = f: m: b.attrValues (b.mapAttrs f m);
  filterAttrs = p: m: b.removeAttrs m (b.filter (k: !(p k m.${k})) (b.attrNames m));
  concatMapAttrs = f: m: b.foldl' (acc: x: acc // x) { } (mapAttrsToList f m);
  # `genericClosure` keeps the first element of each key, in list order.
  firstPerKey =
    startSet:
    b.genericClosure {
      inherit startSet;
      operator = _: [ ];
    };
  uniqBy =
    keyFn: xs:
    map (n: n.x) (
      firstPerKey (
        map (x: {
          key = keyFn x;
          inherit x;
        }) xs
      )
    );
  uniqStrings =
    xs: if b.length xs < 2 then xs else map (n: n.key) (firstPerKey (map (key: { inherit key; }) xs));
  # The names of several attrsets, each once, in order of first appearance.
  namesIn = b.foldl' (acc: m: acc ++ b.attrNames (b.removeAttrs m acc)) [ ];
  uniq =
    xs:
    if b.all b.isString xs then
      uniqStrings xs
    else
      b.foldl' (acc: x: if b.any (same x) acc then acc else acc ++ [ x ]) [ ] xs;
  take =
    n: xs: if n <= 0 then [ ] else b.genList (b.elemAt xs) (if n < b.length xs then n else b.length xs);
  drop =
    n: xs: if n >= b.length xs then [ ] else b.genList (i: b.elemAt xs (i + n)) (b.length xs - n);
  zipWith =
    f: xs: ys:
    b.genList (i: f (b.elemAt xs i) (b.elemAt ys i)) (
      if b.length xs < b.length ys then b.length xs else b.length ys
    );
  hasPrefix = pre: s: b.substring 0 (b.stringLength pre) s == pre;
  hasInfix = needle: hay: needle == "" || b.replaceStrings [ needle ] [ "" ] hay != hay;
  isPlainAttrs = x: b.isAttrs x && !(x ? __functor) && !(isRef x) && (x.type or null) != "derivation";
  isOpaqueLeaf =
    v:
    !b.isAttrs v
    || isRef v
    || (v.__yenType or false)
    || (v ? __sel)
    || (v.__yenMiddleware or false)
    || (v.type or null) == "derivation"
    || (v ? outPath)
    || (v ? stdenv)
    || (v ? legacyPackages)
    || (v ? _type)
    || (v ? __functor)
    || (v ? __yenMany)
    || (v ? __yenLit)
    || (v ? __yenEmit)
    || (v ? __yenBind);
  recursiveMerge =
    a: c:
    a
    // c
    // b.mapAttrs (k: v: if isPlainAttrs a.${k} && isPlainAttrs v then recursiveMerge a.${k} v else v) (
      b.intersectAttrs a c
    );
  fix = f: f (fix f);

  # One `{ value; errors; }` result per key, joined into one result.
  joinResults = errors: results: {
    value = b.mapAttrs (_: x: x.value) results;
    errors = errors ++ b.concatMap (x: x.errors) (b.attrValues results);
  };

  # ── canonical ref identity (zero string tags) ──
  renderKind = path: b.concatStringsSep "." path;
  renderScope = path: b.concatStringsSep "/" (map (seg: "${renderKind seg.kind}:${seg.name}") path);

  refKey =
    x:
    if !b.isAttrs x then
      "val:${b.toJSON x}"
    else
      x._key or (
        if x ? __scope then
          "scope:${x.__scope.id}"
        else if x ? __inst then
          "inst:${renderKind x.__inst.kind}:${x.__inst.name}"
        else if x ? __kind then
          "kind:${renderKind x.__kind}"
        else if x ? __field then
          "field:${renderKind x.__field.kind}:${renderKind x.__field.path}"
        else if x ? __sink then
          "sink:${renderKind x.__sink.kind}:${x.__sink.name}"
        else if x ? __aspect then
          "aspect:${renderKind x.__aspect.path}"
        else if x ? __kit then
          "kit:${x.__kit.name}"
        else if x ? __kitRole then
          "krole:${x.__kitRole.kit}:${x.__kitRole.role}"
        else if x ? __assembly then
          "asm:${x.__assembly.name}"
        else if x ? __assemblyRole then
          "arole:${x.__assemblyRole.assembly}:${x.__assemblyRole.role}"
        else
          "attrs:${b.concatStringsSep "," (names x)}"
      );

  # `x ? k` is false when `x` is not an attrset.
  isKindRef = x: x ? __kind;
  isFieldRef = x: x ? __field;
  isSinkRef = x: x ? __sink;
  isInstRef = x: x ? __inst;
  isScope = x: x ? __scope;
  isAspectRef = x: x ? __aspect;
  isKitRef = x: x ? __kit;
  isKitRoleRef = x: x ? __kitRole;
  isAssemblyRoleRef = x: x ? __assemblyRole;
  isRef =
    x:
    x ? __kind
    || x ? __field
    || x ? __sink
    || x ? __inst
    || x ? __scope
    || x ? __aspect
    || x ? __kit
    || x ? __kitRole
    || x ? __assembly
    || x ? __assemblyRole;

  isCallable =
    x: b.isFunction x || (x ? __functor && !(x ? __rel) && !(isRef x) && isCallable x.__functor);

  fnArgs =
    x:
    if b.isFunction x then
      b.functionArgs x
    else if isCallable x then
      if x ? __functionArgs && b.isAttrs x.__functionArgs then
        x.__functionArgs
      else if b.isFunction x.__functor && b.functionArgs x.__functor == { } then
        fnArgs (x.__functor x)
      else
        { }
    else
      { };

  isForwardSpec =
    raw:
    b.isAttrs raw
    && raw ? emit
    && isPlainAttrs raw
    && b.all (
      k:
      b.elem k [
        "at"
        "emit"
        "wrap"
      ]
    ) (b.attrNames raw);

  scopeMatchesInst = sc: ir: sc.__scope.kind == ir.__inst.kind && sc.__scope.name == ir.__inst.name;

  sameRef =
    a: c:
    if a ? __scope && c ? __inst then
      scopeMatchesInst a c
    else if a ? __inst && c ? __scope then
      scopeMatchesInst c a
    else
      refKey a == refKey c;

  same =
    a: c:
    if !(b.isAttrs a) then
      a == c
    else if isRef a then
      isRef c && sameRef a c
    else
      !(isRef c) && a == c;

  # ── error records & Levenshtein suggestions ──
  errWith =
    from: error: extra:
    {
      class = extra.class or "fixable";
      code = extra.code or "error";
      inherit from error;
    }
    // extra;

  err =
    from: error:
    errWith from error {
      code = "error";
    };

  chars = s: b.genList (i: b.substring i 1 s) (b.stringLength s);
  # One row of the edit distance matrix: each cell is the least of its left, upper, and diagonal way.
  levStep =
    cs: prev: ch:
    b.foldl' (
      row: j:
      row
      ++ [
        (b.head (
          b.sort b.lessThan [
            (b.elemAt row j + 1)
            (b.elemAt prev (j + 1) + 1)
            (b.elemAt prev j + (if b.elemAt cs j == ch then 0 else 1))
          ]
        ))
      ]
    ) [ (b.head prev + 1) ] (b.genList (j: j) (b.length cs));
  levenshtein =
    s: t:
    b.elemAt (b.foldl' (levStep (chars s)) (b.genList (i: i) (b.stringLength s + 1)) (chars t)) (
      b.stringLength s
    );

  # Candidates as `[ distance word ]`, nearest first, then by name.
  rankNear =
    word: cands:
    b.sort b.lessThan (
      map (w: [
        (levenshtein word w)
        w
      ]) cands
    );
  nearLimit = word: if b.stringLength word <= 3 then 2 else 3;
  near =
    word: cands:
    map (x: b.elemAt x 1) (
      take 3 (
        b.filter (x: b.head x <= nearLimit word || b.head x <= b.stringLength word) (rankNear word cands)
      )
    );

  unknown =
    from: path: word: known:
    errWith from "`${word}` is not valid here" {
      code = "unknown-key";
      inherit path;
      near = near word known;
      want = known;
      fix = "use one of the known keys in `want`";
    };

  # ── ref-based data & emission helpers ──
  sameRefOrScope =
    val: parent:
    same val parent
    || (isScope parent && parent ? __instRef && same val parent.__instRef)
    || (isScope val && val ? __instRef && same val.__instRef parent);

  pointsToVal =
    parent: v:
    if v == null then
      false
    else if b.isList v then
      b.any (r: sameRefOrScope r parent) v
    else
      sameRefOrScope v parent;

  pointing = fieldRef: instances: {
    __yenSpawnPoint = {
      field = fieldRef;
      inherit instances;
    };
    __functor =
      _: parent: filterAttrs (_: inst: pointsToVal parent (getAt fieldRef.__field.path inst)) instances;
  };

  matching = fieldRef: instances: {
    __yenSpawnMatch = {
      field = fieldRef;
      inherit instances;
    };
  };

  cascade = fieldRef: scopes: first (v: v != null) (map (s: getAt fieldRef.__field.path s) scopes);

  many = items: { __yenMany = toList items; };
  lit = val: { __yenLit = val; };
  emit = sinkRef: value: {
    __yenEmit = {
      sink = sinkRef;
      inherit value;
    };
  };
in
{
  inherit
    toList
    optional
    optionals
    first
    reverse
    genAttrs
    keySet
    names
    getAt
    mapAttrsToList
    filterAttrs
    concatMapAttrs
    uniqBy
    uniqStrings
    namesIn
    uniq

    take
    drop
    zipWith
    hasPrefix
    hasInfix
    isPlainAttrs
    isOpaqueLeaf
    recursiveMerge
    fix
    joinResults
    renderKind
    renderScope
    refKey
    isKindRef
    isFieldRef
    isSinkRef
    isInstRef
    isScope
    isAspectRef
    isKitRef
    isKitRoleRef
    isAssemblyRoleRef
    isRef
    isCallable
    fnArgs
    isForwardSpec
    same
    sameRefOrScope
    pointsToVal
    errWith
    err
    near
    unknown
    pointing
    matching
    cascade
    many
    lit
    emit
    ;
}
