# Shared core helpers: single canonical copy of collection, ref, error, suggestion, and data helpers.
_:
let
  b = builtins;

  # ── lists & attrsets ──
  toList = x: if b.isList x then x else [ x ];
  optional = cond: x: if cond then [ x ] else [ ];
  orNull = cond: x: if cond then x else null;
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
  keySet = ks: genAttrs ks (_: true);
  names = m: b.sort (x: y: x < y) (b.attrNames m);
  nest = path: v: if path == [ ] then v else { ${b.head path} = nest (b.tail path) v; };
  getAt = path: m: b.foldl' (acc: k: if b.isAttrs acc && acc ? ${k} then acc.${k} else null) m path;
  hasAt =
    path: m: path == [ ] || (b.isAttrs m && m ? ${b.head path} && hasAt (b.tail path) m.${b.head path});
  flatten = xs: b.concatMap (x: if b.isList x then flatten x else [ x ]) xs;
  mapAttrsToList = f: m: map (k: f k m.${k}) (names m);
  filterAttrs =
    p: m:
    b.listToAttrs (
      b.concatMap (
        k:
        if p k m.${k} then
          [
            {
              name = k;
              value = m.${k};
            }
          ]
        else
          [ ]
      ) (names m)
    );
  concatMapAttrs = f: m: b.foldl' (acc: k: acc // f k m.${k}) { } (names m);
  uniqStepWith =
    acc: x: k:
    if acc.seen ? ${k} then
      acc
    else
      {
        seen = acc.seen // {
          ${k} = true;
        };
        out = acc.out ++ [ x ];
      };
  uniqBy =
    keyFn: xs:
    (b.foldl' (acc: x: uniqStepWith acc x (keyFn x)) {
      seen = { };
      out = [ ];
    } xs).out;
  uniq = xs: b.foldl' (acc: x: if b.any (same x) acc then acc else acc ++ [ x ]) [ ] xs;
  sortBy = keyFn: xs: b.sort (x: y: keyFn x < keyFn y) xs;
  take =
    n: xs: if n <= 0 then [ ] else b.genList (b.elemAt xs) (if n < b.length xs then n else b.length xs);
  drop =
    n: xs: if n >= b.length xs then [ ] else b.genList (i: b.elemAt xs (i + n)) (b.length xs - n);
  zipWith =
    f: xs: ys:
    b.genList (i: f (b.elemAt xs i) (b.elemAt ys i)) (
      if b.length xs < b.length ys then b.length xs else b.length ys
    );
  hasPrefix =
    pre: s: b.stringLength s >= b.stringLength pre && b.substring 0 (b.stringLength pre) s == pre;
  hasInfixStep =
    needle: hay: nl: hl: i:
    if i + nl > hl then
      false
    else if b.substring i nl hay == needle then
      true
    else
      hasInfixStep needle hay nl hl (i + 1);
  hasInfix =
    needle: hay:
    if needle == "" then
      true
    else
      hasInfixStep needle hay (b.stringLength needle) (b.stringLength hay) 0;
  words = s: b.filter (x: b.isString x && x != "") (b.split "[[:space:]]+" s);
  isPlainAttrs = x: b.isAttrs x && !isRef x && (x.type or null) != "derivation" && !(x ? __functor);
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
    // b.mapAttrs (
      k: v: if a ? ${k} && isPlainAttrs a.${k} && isPlainAttrs v then recursiveMerge a.${k} v else v
    ) c;
  fix = f: (x: x) (f (fix f));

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

  isKindRef = x: b.isAttrs x && x ? __kind;
  isFieldRef = x: b.isAttrs x && x ? __field;
  isSinkRef = x: b.isAttrs x && x ? __sink;
  isInstRef = x: b.isAttrs x && x ? __inst;
  isScope = x: b.isAttrs x && x ? __scope;
  isAspectRef = x: b.isAttrs x && x ? __aspect;
  isKitRef = x: b.isAttrs x && x ? __kit;
  isKitRoleRef = x: b.isAttrs x && x ? __kitRole;
  isAssemblyRef = x: b.isAttrs x && x ? __assembly;
  isAssemblyRoleRef = x: b.isAttrs x && x ? __assemblyRole;
  isRelRef = x: b.isAttrs x && x ? __rel;
  isRef =
    x:
    isKindRef x
    || isFieldRef x
    || isSinkRef x
    || isInstRef x
    || isScope x
    || isAspectRef x
    || isKitRef x
    || isKitRoleRef x
    || isAssemblyRef x
    || isAssemblyRoleRef x;

  isCallable =
    x:
    b.isFunction x
    || (b.isAttrs x && !(isRef x) && !(isRelRef x) && x ? __functor && isCallable x.__functor);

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

  same =
    a: c:
    if isScope a && isInstRef c then
      scopeMatchesInst a c
    else if isInstRef a && isScope c then
      scopeMatchesInst c a
    else if isRef a || isRef c then
      isRef a && isRef c && refKey a == refKey c
    else
      a == c;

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
  min2 = x: y: if x < y then x else y;
  min3 =
    x: y: z:
    min2 (min2 x y) z;
  levCell =
    cs: ch: prev: row: j:
    row
    ++ [
      (min3 (b.elemAt row (b.length row - 1) + 1) (b.elemAt prev (j + 1) + 1) (
        b.elemAt prev j + (if b.elemAt cs j == ch then 0 else 1)
      ))
    ];
  levStep =
    cs: ch: prev:
    b.foldl' (levCell cs ch prev) [ (b.head prev + 1) ] (b.genList (j: j) (b.length cs));
  levenshtein =
    s: t:
    b.elemAt (b.foldl' (prev: ch: levStep (chars s) ch prev) (b.genList (i: i) (b.stringLength s + 1)) (
      chars t
    )) (b.stringLength s);

  rankNear =
    word: cands:
    b.sort (x: y: if x.d == y.d then x.w < y.w else x.d < y.d) (
      map (w: {
        inherit w;
        d = levenshtein word w;
      }) cands
    );
  nearLimit = word: if b.stringLength word <= 3 then 2 else 3;
  near =
    word: cands:
    map (x: x.w) (
      take 3 (
        b.filter (x: x.d <= nearLimit word || cands == [ ] || x.d <= b.stringLength word) (
          rankNear word cands
        )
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
    orNull
    first
    reverse
    genAttrs
    keySet
    names
    nest
    getAt
    hasAt
    flatten
    mapAttrsToList
    filterAttrs
    concatMapAttrs
    uniqBy
    uniq
    sortBy
    take
    drop
    zipWith
    hasPrefix
    hasInfix
    words
    isPlainAttrs
    isOpaqueLeaf
    recursiveMerge
    fix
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
    isAssemblyRef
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
    levenshtein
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
