# Unified type system and complete recursive secret redaction.
# Zero string enums: domain categories use data-only kinds (`yen.kinds.gpu = {};`).
# Zero errors/deep split: composite types validate cleanly in one pass.
self:
let
  b = builtins;
  h = self._core.helpers;

  mkType =
    spec:
    {
      __yenType = true;
      name = spec.name or "any";
      desc = spec.desc or spec.name or "any";
      checkFn = spec.checkFn or (_: true);
      hasDefault = spec.hasDefault or false;
      default = spec.default or null;
      deriveFn = spec.deriveFn or null;
      combine = spec.combine or null;
      secret = spec.secret or false;
      elemType = spec.elemType or null;
      kindRef = spec.kindRef or null;
      nullable = spec.nullable or false;
      raw = spec.raw or false;
    }
    // spec;

  isType = x: b.isAttrs x && (x.__yenType or false || h.isKindRef x);

  toType =
    t:
    if h.isKindRef t then
      mkType {
        name = "kind:${h.renderKind t.__kind}";
        desc = "instance of kind `${h.renderKind t.__kind}`";
        kindRef = t;
      }
    else
      t;

  # ── primitives & combinators ──
  str = mkType {
    name = "str";
    desc = "a string";
    checkFn = b.isString;
  };
  int = mkType {
    name = "int";
    desc = "an integer";
    checkFn = b.isInt;
  };
  number = mkType {
    name = "number";
    desc = "an int or float";
    checkFn = x: b.isInt x || b.isFloat x;
  };
  bool = mkType {
    name = "bool";
    desc = "a boolean";
    checkFn = b.isBool;
  };
  port = mkType {
    name = "port";
    desc = "an integer TCP/UDP port (1..65535)";
    checkFn = x: b.isInt x && x >= 1 && x <= 65535;
  };
  path = mkType {
    name = "path";
    desc = "a Nix path";
    checkFn = b.isPath;
  };
  attrs = mkType {
    name = "attrs";
    desc = "an attribute set";
    checkFn = b.isAttrs;
  };
  any = mkType {
    name = "any";
    desc = "any value";
    checkFn = _: true;
  };
  rawFunction = mkType {
    name = "rawFunction";
    desc = "a function passed verbatim without arg-filling";
    raw = true;
    checkFn = h.isCallable;
  };
  functionTo =
    retType:
    mkType {
      name = "functionTo(${(toType retType).name})";
      desc = "a function returning ${(toType retType).desc}";
      checkFn = h.isCallable;
    };

  kind = mkType {
    name = "kind";
    desc = "a kind reference";
    checkFn = h.isKindRef;
  };
  field = mkType {
    name = "field";
    desc = "a field reference";
    checkFn = h.isFieldRef;
  };
  sink = mkType {
    name = "sink";
    desc = "a sink reference";
    checkFn = h.isSinkRef;
  };
  aspect = mkType {
    name = "aspect";
    desc = "an aspect reference";
    checkFn = h.isAspectRef;
  };
  kit = mkType {
    name = "kit";
    desc = "a kit reference";
    checkFn = h.isKitRef;
  };
  role = mkType {
    name = "role";
    desc = "a kit role or assembly role reference";
    checkFn = x: h.isKitRoleRef x || h.isAssemblyRoleRef x;
  };
  selector = mkType {
    name = "selector";
    desc = "an `at` selector or ref";
    checkFn = x: b.isBool x || b.isList x || b.isFunction x || h.isRef x || b.isAttrs x;
  };

  is =
    pred: desc:
    mkType {
      name = "pred:${desc}";
      inherit desc;
      checkFn = pred;
    };

  opt =
    t: def:
    (toType t)
    // {
      hasDefault = true;
      default = def;
    };

  maybeWith =
    inner:
    inner
    // {
      name = "maybe(${inner.name})";
      desc = "${inner.desc} or null";
      nullable = true;
      hasDefault = true;
      default = if inner.hasDefault then inner.default else null;
      elemType = inner;
      outerKind = "maybe";
    };
  maybe = t: maybeWith (toType t);

  listOfWith =
    inner:
    mkType {
      name = "listOf(${inner.name})";
      desc = "a list of ${inner.desc}";
      outerKind = "listOf";
      elemType = inner;
      inherit (inner) secret;
      checkFn = b.isList;
    };
  listOf = t: listOfWith (toType t);

  attrsOfWith =
    inner:
    mkType {
      name = "attrsOf(${inner.name})";
      desc = "an attrset of ${inner.desc}";
      outerKind = "attrsOf";
      elemType = inner;
      inherit (inner) secret;
      checkFn = b.isAttrs;
    };
  attrsOf = t: attrsOfWith (toType t);

  record =
    fields:
    (
      fMap:
      mkType {
        name = "record({ ${b.concatStringsSep ", " (h.names fields)} })";
        desc = "a structured record with fields ${b.concatStringsSep ", " (h.names fields)}";
        outerKind = "record";
        fields = fMap;
        recordFields = fMap;
        checkFn = h.isPlainAttrs;
      }
    )
      (b.mapAttrs (_: toType) fields);

  applyDefaults =
    schema: val:
    if !isType schema then
      val
    else
      (
        ty:
        if val == null then
          if ty.nullable then
            null
          else if ty.hasDefault then
            applyDefaults ty ty.default
          else
            null
        else if (ty.outerKind or null) == "maybe" then
          applyDefaults ty.elemType val
        else if (ty.outerKind or null) == "listOf" && b.isList val then
          map (applyDefaults ty.elemType) val
        else if (ty.outerKind or null) == "attrsOf" && h.isPlainAttrs val then
          b.mapAttrs (_: applyDefaults ty.elemType) val
        else if (ty.outerKind or null) == "record" && h.isPlainAttrs val then
          (
            rFields:
            val
            // b.listToAttrs (
              b.concatMap (
                k:
                (
                  fTy:
                  if val ? ${k} then
                    [
                      {
                        name = k;
                        value = applyDefaults fTy val.${k};
                      }
                    ]
                  else if fTy.hasDefault then
                    [
                      {
                        name = k;
                        value = applyDefaults fTy fTy.default;
                      }
                    ]
                  else
                    [ ]
                )
                  rFields.${k}
              ) (h.names rFields)
            )
          )
            (ty.recordFields or ty.fields or { })
        else
          val
      )
        (toType schema);

  recordWithDefaults = applyDefaults;

  derive = t: fn: (toType t) // { deriveFn = fn; };
  combine = combiner: t: (toType t) // { combine = combiner; };

  secret =
    t:
    (toType t)
    // {
      name = "secret(${(toType t).name})";
      secret = true;
    };

  # ── type checking ──
  checkKindRef =
    subtypes: wantKind: val:
    (h.isInstRef val || h.isScope val)
    && b.elem (h.renderKind (if h.isInstRef val then val.__inst.kind else val.__scope.kind)) (
      subtypes.${h.renderKind wantKind.__kind} or [ (h.renderKind wantKind.__kind) ]
    );

  typeErr = from: path: ty: val: msg: [
    (h.errWith from msg {
      code = "type-mismatch";
      inherit path;
      want = ty.desc;
      got = if ty.secret then "<redacted>" else b.typeOf val;
      fix = "supply ${ty.desc}";
    })
  ];

  checkList =
    subtypes: from: path: ty: val:
    if !b.isList val then
      typeErr from path ty val "expected ${ty.desc}"
    else
      b.concatLists (
        b.genList (i: checkWith subtypes from (path ++ [ (toString i) ]) ty.elemType (b.elemAt val i)) (
          b.length val
        )
      );

  checkAttrs =
    subtypes: from: path: ty: val:
    if !h.isPlainAttrs val then
      typeErr from path ty val "expected ${ty.desc}"
    else
      b.concatMap (k: checkWith subtypes from (path ++ [ k ]) ty.elemType val.${k}) (h.names val);

  checkRecord =
    subtypes: from: path: ty: val:
    if !h.isPlainAttrs val then
      typeErr from path ty val "expected ${ty.desc}"
    else
      (b.concatMap (
        k:
        if ty.fields ? ${k} then
          checkWith subtypes from (path ++ [ k ]) ty.fields.${k} val.${k}
        else
          [
            (h.errWith from "unknown field `${k}` in record" {
              code = "unknown-field";
              path = path ++ [ k ];
              near = h.near k (h.names ty.fields);
              want = h.names ty.fields;
              fix = "use one of the declared record fields";
            })
          ]
      ) (h.names val))
      ++ (b.concatMap (
        k:
        if val ? ${k} || ty.fields.${k}.hasDefault then
          [ ]
        else
          [
            (h.errWith from "missing required field `${k}` in record" {
              code = "missing-field";
              path = path ++ [ k ];
              want = ty.fields.${k}.desc;
              fix = "provide `${k}` or mark it with `types.opt` / `types.maybe`";
            })
          ]
      ) (h.names ty.fields));

  checkTy =
    subtypes: from: path: ty: val:
    if val == null && ty.nullable then
      [ ]
    else if (ty.outerKind or null) == "maybe" then
      checkWith subtypes from path ty.elemType val
    else if (ty.outerKind or null) == "listOf" then
      checkList subtypes from path ty val
    else if (ty.outerKind or null) == "attrsOf" then
      checkAttrs subtypes from path ty val
    else if (ty.outerKind or null) == "record" then
      checkRecord subtypes from path ty val
    else if ty.kindRef != null then
      if checkKindRef subtypes ty.kindRef val then [ ] else typeErr from path ty val "expected ${ty.desc}"
    else if ty.checkFn val then
      [ ]
    else
      typeErr from path ty val "expected ${ty.desc}";

  checkWith =
    subtypes: from: path: t: val:
    if !isType t then
      [
        (h.errWith from "expected a Yen type declaration" {
          code = "bad-type";
          inherit path;
          fix = "use `types.*` or a `yen.kinds.<name>` reference";
        })
      ]
    else
      checkTy subtypes from path (toType t) val;

  # ── complete JSON-safe recursive secret redaction ──
  jsonSafe =
    x:
    if x == null || b.isBool x || b.isInt x || b.isFloat x || b.isString x then
      x
    else if b.isPath x then
      toString x
    else if b.isFunction x then
      "<fn>"
    else if h.isRef x then
      h.refKey x
    else if b.isList x then
      map jsonSafe x
    else if b.isAttrs x then
      if (x.type or null) == "derivation" then
        "<drv:${x.name or "derivation"}>"
      else if x ? __functor then
        "<functor>"
      else
        b.listToAttrs (
          map (k: {
            name = k;
            value = jsonSafe x.${k};
          }) (h.names x)
        )
    else
      "<unknown>";

  secretHash = v: "sha256:${b.hashString "sha256" (b.toJSON (jsonSafe v))}";

  hasSecret =
    t:
    (
      ty:
      ty.secret
      || (ty.elemType != null && hasSecret ty.elemType)
      || ((ty.outerKind or null) == "record" && b.any hasSecret (b.attrValues ty.fields))
    )
      (toType t);

  redactTy =
    ty: val:
    if val == null then
      null
    else if ty.secret then
      if (ty.outerKind or null) == "listOf" && b.isList val then
        map secretHash val
      else if (ty.outerKind or null) == "attrsOf" && h.isPlainAttrs val then
        b.mapAttrs (_: secretHash) val
      else
        secretHash val
    else if (ty.outerKind or null) == "maybe" then
      redactByType ty.elemType val
    else if (ty.outerKind or null) == "listOf" && b.isList val then
      map (redactByType ty.elemType) val
    else if (ty.outerKind or null) == "attrsOf" && h.isPlainAttrs val then
      b.mapAttrs (_: redactByType ty.elemType) val
    else if (ty.outerKind or null) == "record" && h.isPlainAttrs val then
      b.mapAttrs (k: v: if ty.fields ? ${k} then redactByType ty.fields.${k} v else v) val
    else
      val;

  redactByType = t: val: redactTy (toType t) val;

  redactTree =
    schemaNode: data:
    if isType schemaNode then
      redactByType schemaNode data
    else if !h.isPlainAttrs data || !b.isAttrs schemaNode then
      data
    else
      b.mapAttrs (k: v: if schemaNode ? ${k} then redactTree schemaNode.${k} v else v) data;
in
{
  inherit
    mkType
    isType
    toType
    str
    int
    number
    bool
    port
    path
    attrs
    any
    rawFunction
    functionTo
    kind
    field
    sink
    aspect
    kit
    role
    selector
    is
    opt
    maybe
    listOf
    attrsOf
    record
    applyDefaults
    recordWithDefaults
    derive
    combine
    secret
    checkWith
    jsonSafe
    secretHash
    hasSecret
    redactByType
    redactTree
    ;
}
