# Field matchers and static schema validation for `at.where` clauses.
# Zero string tags: values match scalars, Yen refs, or nested field structures.
self:
let
  b = builtins;
  h = self._core.helpers;
  t = self._core.types;

  selfRef = {
    __match = "self";
  };
  neq = val: {
    __match = "neq";
    inherit val;
  };
  gt = val: {
    __match = "gt";
    inherit val;
  };
  gte = val: {
    __match = "gte";
    inherit val;
  };
  lt = val: {
    __match = "lt";
    inherit val;
  };
  lte = val: {
    __match = "lte";
    inherit val;
  };
  oneOf = vals: {
    __match = "oneOf";
    vals = h.toList vals;
  };
  contains = val: {
    __match = "contains";
    inherit val;
  };
  nonEmpty = {
    __match = "nonEmpty";
  };
  exists = {
    __match = "exists";
  };
  isNull = {
    __match = "isNull";
  };
  matches = val: {
    __match = "matches";
    inherit val;
  };

  isMatcher = x: b.isAttrs x && x ? __match;

  isOrderedPair =
    a: c: (b.isInt a && b.isInt c) || (b.isFloat a && b.isFloat c) || (b.isString a && b.isString c);

  sameValue =
    actual: target:
    if actual == null then
      target == null
    else if h.isRef target then
      h.sameRefOrScope actual target
    else
      actual == target;

  resolveNode =
    tree: actual:
    if h.isInstRef actual then
      tree.instData.${h.renderKind actual.__inst.kind}.${actual.__inst.name} or null
    else if h.isScope actual then
      tree.scopeData.${actual.__scope.id} or actual.data or null
    else if h.isPlainAttrs actual then
      actual
    else
      null;

  evalSpecial =
    tree: env: curData: m: actual:
    if m.__match == "self" then
      sameValue actual env.self
    else if m.__match == "neq" then
      !(evalMatcher tree env curData m.val actual)
    else if m.__match == "gt" then
      isOrderedPair actual m.val && actual > m.val
    else if m.__match == "gte" then
      isOrderedPair actual m.val && actual >= m.val
    else if m.__match == "lt" then
      isOrderedPair actual m.val && actual < m.val
    else if m.__match == "lte" then
      isOrderedPair actual m.val && actual <= m.val
    else if m.__match == "oneOf" then
      b.any (v: evalMatcher tree env curData v actual) m.vals
    else if m.__match == "contains" then
      if b.isList actual then
        b.any (x: evalMatcher tree env curData m.val x) actual
      else if b.isString actual && b.isString m.val then
        h.hasInfix m.val actual
      else
        false
    else if m.__match == "nonEmpty" then
      actual != null
      && (
        (b.isList actual && actual != [ ])
        || (h.isPlainAttrs actual && actual != { })
        || (b.isString actual && actual != "")
      )
    else if m.__match == "exists" then
      actual != null
    else if m.__match == "isNull" then
      actual == null
    else if m.__match == "matches" then
      b.isString actual && b.match m.val actual != null
    else
      false;

  evalAttrs =
    tree: env: curData: m: node:
    node != null && b.all (k: evalMatcher tree env curData m.${k} (node.${k} or null)) (h.names m);

  evalMatcher =
    tree: env: curData: m: actual:
    if isMatcher m then
      evalSpecial tree env curData m actual
    else if h.isPlainAttrs m then
      evalAttrs tree env curData m (resolveNode tree actual)
    else
      sameValue actual m;

  evalWhere =
    tree: env: cur: clause:
    evalAttrs tree env (resolveNode tree cur) clause.match (resolveNode tree cur);

  # ── static field schema validation ──
  nextSchemaFromType =
    kinds: ty:
    if ty.kindRef != null then
      kinds.${h.renderKind ty.kindRef.__kind}.fields or { }
    else if (ty.outerKind or null) == "listOf" && (ty.elemType.kindRef or null) != null then
      kinds.${h.renderKind ty.elemType.kindRef.__kind}.fields or { }
    else
      null;

  nextSchemaAt =
    kinds: ty:
    if ty == null then
      null
    else if t.isType ty then
      nextSchemaFromType kinds (t.toType ty)
    else if h.isPlainAttrs ty then
      ty
    else
      null;

  validateEntry =
    kinds: from: kindName: path: fieldsSchema: k: val:
    if fieldsSchema == null then
      [ ]
    else if k == "name" && path == [ ] then
      [ ]
    else if !(fieldsSchema ? ${k}) then
      [
        (h.errWith from "unknown field `${h.renderKind (path ++ [ k ])}` on kind `${kindName}`" {
          code = "unknown-field";
          kind = kindName;
          path = path ++ [ k ];
          near = h.near k (h.names fieldsSchema ++ (if path == [ ] then [ "name" ] else [ ]));
          want = h.names fieldsSchema ++ (if path == [ ] then [ "name" ] else [ ]);
          fix = "use a declared field of kind `${kindName}`";
        })
      ]
    else if h.isPlainAttrs val && !isMatcher val then
      validateWhere kinds from kindName (path ++ [ k ]) (nextSchemaAt kinds fieldsSchema.${k}) val
    else
      [ ];

  validateWhere =
    kinds: from: kindName: path: fieldsSchema: m:
    if !h.isPlainAttrs m || isMatcher m || fieldsSchema == null then
      [ ]
    else
      b.concatMap (k: validateEntry kinds from kindName path fieldsSchema k m.${k}) (h.names m);
in
{
  inherit
    selfRef
    neq
    gt
    gte
    lt
    lte
    oneOf
    contains
    nonEmpty
    exists
    isNull
    matches
    isMatcher
    evalWhere
    validateWhere
    ;
}
