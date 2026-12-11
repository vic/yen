# Closed relational `at` selector algebra.
# Every `at` selector is pure Nix data (refs + combinators + Datalog rules/relations — zero string tags)
# and compiles directly into Tupu-inspired Datalog rules in `select_compile.nix`.
self:
let
  b = builtins;
  h = self._core.helpers;
  m = self._core.match;

  conjKeys = [
    "kind"
    "instance"
    "aspect"
    "role"
    "relation"
    "rule"
    "where"
    "parent"
    "under"
    "nearest"
    "child"
    "has"
    "sibling"
    "via"
    "targetOf"
    "also"
    "orElse"
    "except"
    "pred"
  ];

  wrap =
    ast:
    ast
    // {
      where =
        w:
        wrap (all [
          ast
          {
            __sel = "where";
            match = w;
          }
        ]);
      parent =
        p:
        wrap (all [
          ast
          {
            __sel = "axis";
            axis = "parent";
            item = toAst p;
          }
        ]);
      under =
        u:
        wrap (all [
          ast
          {
            __sel = "axis";
            axis = "under";
            item = toAst u;
          }
        ]);
      nearest =
        k: sel:
        wrap (all [
          ast
          {
            __sel = "axis";
            axis = "nearest";
            of = toAst k;
            item = toAst sel;
          }
        ]);
      child =
        c:
        wrap (all [
          ast
          {
            __sel = "axis";
            axis = "child";
            item = toAst c;
          }
        ]);
      has =
        c:
        wrap (all [
          ast
          {
            __sel = "axis";
            axis = "has";
            item = toAst c;
          }
        ]);
      sibling =
        s:
        wrap (all [
          ast
          {
            __sel = "axis";
            axis = "sibling";
            item = toAst s;
          }
        ]);
      via =
        f: target:
        wrap (all [
          ast
          {
            __sel = "via";
            field = f;
            item = toAst target;
          }
        ]);
      targetOf =
        f: target:
        wrap (all [
          ast
          {
            __sel = "targetOf";
            field = f;
            item = toAst target;
          }
        ]);
      also =
        rhs:
        wrap (all [
          ast
          rhs
        ]);
      orElse =
        rhs:
        wrap (anyOf [
          ast
          rhs
        ]);
      except =
        rhs:
        wrap (all [
          ast
          (not rhs)
        ]);
    };

  any = wrap {
    __sel = "bool";
    val = true;
  };
  none = wrap {
    __sel = "bool";
    val = false;
  };

  flattenAll =
    xs:
    b.concatMap (
      x:
      if (x.__sel or null) == "all" then
        x.items
      else if (x.__sel or null) == "bool" && x.val then
        [ ]
      else
        [ x ]
    ) xs;

  allFrom =
    items:
    if items == [ ] then
      any
    else if b.length items == 1 then
      wrap (b.head items)
    else
      wrap {
        __sel = "all";
        inherit items;
      };

  all = xs: if xs == [ ] then any else allFrom (flattenAll (map toAst xs));

  flattenAny =
    xs:
    b.concatMap (
      x:
      if (x.__sel or null) == "any" then
        x.items
      else if (x.__sel or null) == "bool" && !x.val then
        [ ]
      else
        [ x ]
    ) xs;

  anyFrom =
    items:
    if items == [ ] then
      none
    else if b.length items == 1 then
      wrap (b.head items)
    else
      wrap {
        __sel = "any";
        inherit items;
      };

  anyOf = xs: if xs == [ ] then none else anyFrom (flattenAny (map toAst xs));

  not =
    x:
    wrap {
      __sel = "not";
      item = toAst x;
    };

  kind =
    k:
    if h.isKindRef k then
      wrap {
        __sel = "kind";
        kind = k.__kind;
      }
    else
      wrap {
        __sel = "error";
        code = "bad-selector";
        error = "expected a kind reference in `at.kind`";
      };

  where =
    w:
    wrap {
      __sel = "where";
      match = w;
    };
  parent =
    s:
    wrap {
      __sel = "axis";
      axis = "parent";
      item = toAst s;
    };
  under =
    s:
    wrap {
      __sel = "axis";
      axis = "under";
      item = toAst s;
    };
  nearest =
    k: s:
    wrap {
      __sel = "axis";
      axis = "nearest";
      of = toAst k;
      item = toAst s;
    };
  child =
    s:
    wrap {
      __sel = "axis";
      axis = "child";
      item = toAst s;
    };
  has =
    s:
    wrap {
      __sel = "axis";
      axis = "has";
      item = toAst s;
    };
  sibling =
    s:
    wrap {
      __sel = "axis";
      axis = "sibling";
      item = toAst s;
    };
  via =
    f: s:
    wrap {
      __sel = "via";
      field = f;
      item = toAst s;
    };
  targetOf =
    f: s:
    wrap {
      __sel = "targetOf";
      field = f;
      item = toAst s;
    };
  pred =
    label: fn:
    wrap {
      __sel = "pred";
      inherit label fn;
    };

  # Direct pure-Nix Datalog rule as an `at` selector:
  # `at.rule ({ S, Edge, ... }: { scope = S; pos = [ ... ]; neg = [ ... ]; aggs = [ ... ]; })`
  rule =
    fn:
    if b.isFunction fn then
      wrap {
        __sel = "rule";
        inherit fn;
      }
    else
      wrap {
        __sel = "error";
        code = "bad-selector";
        error = "`at.rule` expects a Datalog rule function `{ S, ... }: { scope = S; pos = [ ... ]; }`";
      };

  isRelRef = x: b.isAttrs x && x ? __rel;

  isSelector =
    x:
    b.isBool x
    || (
      b.isAttrs x
      && (
        x ? __sel
        || h.isKindRef x
        || h.isInstRef x
        || h.isAspectRef x
        || h.isKitRoleRef x
        || h.isAssemblyRoleRef x
        || isRelRef x
        || (h.isPlainAttrs x && x != { } && b.all (k: b.elem k conjKeys) (h.names x))
      )
    )
    || (b.isList x && x != [ ] && b.all isSelector x);

  conjEntry =
    k: v:
    if
      k == "kind" || k == "instance" || k == "aspect" || k == "role" || k == "relation" || k == "also"
    then
      toAst v
    else if k == "rule" then
      rule v
    else if k == "where" then
      {
        __sel = "where";
        match = v;
      }
    else if k == "parent" || k == "under" || k == "child" || k == "has" || k == "sibling" then
      {
        __sel = "axis";
        axis = k;
        item = toAst v;
      }
    else if k == "nearest" then
      if b.isAttrs v && v ? of && v ? match then
        {
          __sel = "axis";
          axis = "nearest";
          of = toAst v.of;
          item = toAst v.match;
        }
      else
        toAst v
    else if k == "via" then
      if b.isAttrs v && v ? field then
        {
          __sel = "via";
          inherit (v) field;
          item = toAst (v.match or any);
        }
      else
        {
          __sel = "error";
          code = "bad-selector";
          error = "`via` in conjunction requires `{ field; match?; }`";
        }
    else if k == "targetOf" then
      if b.isAttrs v && v ? field then
        {
          __sel = "targetOf";
          inherit (v) field;
          item = toAst (v.match or any);
        }
      else
        {
          __sel = "error";
          code = "bad-selector";
          error = "`targetOf` in conjunction requires `{ field; match?; }`";
        }
    else if k == "orElse" then
      anyOf (h.toList v)
    else if k == "except" then
      not (anyOf (h.toList v))
    else if k == "pred" then
      if b.isFunction v then
        pred "<fn>" v
      else
        {
          __sel = "error";
          code = "bad-selector";
          error = "`pred` expects a function";
        }
    else
      {
        __sel = "error";
        code = "selector-key";
        key = k;
        error = "unknown selector key `${k}`";
      };

  toAst =
    x:
    if x == null then
      none
    else if b.isBool x then
      {
        __sel = "bool";
        val = x;
      }
    else if b.isAttrs x && x ? __sel then
      x
    else if h.isKindRef x then
      {
        __sel = "kind";
        kind = x.__kind;
      }
    else if h.isInstRef x then
      {
        __sel = "instance";
        kind = x.__inst.kind;
        name = x.__inst.name;
      }
    else if h.isAspectRef x then
      {
        __sel = "aspect";
        path = x.__aspect.path;
      }
    else if h.isKitRoleRef x then
      {
        __sel = "kitRole";
        kit = x.__kitRole.kit;
        role = x.__kitRole.role;
      }
    else if h.isAssemblyRoleRef x then
      {
        __sel = "assemblyRole";
        assembly = x.__assemblyRole.assembly;
        role = x.__assemblyRole.role;
      }
    else if isRelRef x then
      {
        __sel = "rel";
        rel = x.__rel;
        arity = x.__arity or 1;
      }
    else if b.isList x then
      anyOf x
    else if b.isFunction x then
      {
        __sel = "pred";
        label = "<fn>";
        fn = x;
      }
    else if b.isAttrs x then
      if x == { } then any else all (map (k: conjEntry k x.${k}) (h.names x))
    else
      {
        __sel = "error";
        code = "bad-selector";
        error = "invalid `at` selector of type `${b.typeOf x}`";
      };

  attachMethodsWith =
    s: ref:
    ref
    // {
      where = w: (wrap s).where w;
      parent = p: (wrap s).parent p;
      under = u: (wrap s).under u;
      nearest = k: sel: (wrap s).nearest k sel;
      child = c: (wrap s).child c;
      has = c: (wrap s).has c;
      sibling = sb: (wrap s).sibling sb;
      via = f: tg: (wrap s).via f tg;
      targetOf = f: tg: (wrap s).targetOf f tg;
      also = rhs: (wrap s).also rhs;
      orElse = rhs: (wrap s).orElse rhs;
      except = rhs: (wrap s).except rhs;
    };
  attachMethods = ref: attachMethodsWith (toAst ref) ref;

  foldSub =
    f: node:
    if node.__sel == "all" || node.__sel == "any" then
      map (fold f) node.items
    else if node.__sel == "not" || node.__sel == "via" || node.__sel == "targetOf" then
      [ (fold f node.item) ]
    else if node.__sel == "axis" then
      (if node ? of then [ (fold f node.of) ] else [ ]) ++ [ (fold f node.item) ]
    else
      [ ];

  fold = f: node: f node (foldSub f node);

  hasDownward =
    sel:
    fold (
      node: sub:
      (
        (node.__sel == "axis")
        && b.elem node.axis [
          "child"
          "has"
          "sibling"
        ]
      )
      || b.any (x: x) sub
    ) (toAst sel);

  nodeOwnRefs =
    node:
    if node.__sel == "kind" then
      [ "kind:${h.renderKind node.kind}" ]
    else if node.__sel == "instance" then
      [ "inst:${h.renderKind node.kind}:${node.name}" ]
    else if node.__sel == "aspect" then
      [ "aspect:${h.renderKind node.path}" ]
    else if node.__sel == "kitRole" then
      [ "krole:${node.kit}:${node.role}" ]
    else if node.__sel == "assemblyRole" then
      [ "arole:${node.assembly}:${node.role}" ]
    else if node.__sel == "rel" then
      [ node.rel ]
    else
      [ ];

  refsOf = sel: fold (node: sub: nodeOwnRefs node ++ b.concatLists sub) (toAst sel);

  # ── static validation ──
  knownKindIn =
    items:
    h.first (k: k != null) (
      map (it: if it.__sel == "kind" || it.__sel == "instance" then h.renderKind it.kind else null) items
    );

  targetKindFromType =
    ty:
    if ty != null && ty.kindRef != null then
      h.renderKind ty.kindRef.__kind
    else if
      ty != null && (ty.outerKind or null) == "listOf" && (ty.elemType.kindRef or null) != null
    then
      h.renderKind ty.elemType.kindRef.__kind
    else
      null;

  fieldTypeAt =
    kinds: node:
    (fSchema: if fSchema == null then null else self._core.types.toType fSchema) (
      h.getAt node.field.__field.path (kinds.${h.renderKind node.field.__field.kind}.fields or { })
    );

  targetKindOfField = kinds: node: targetKindFromType (fieldTypeAt kinds node);

  validateAll =
    kinds: from: kindName: node: k:
    b.concatMap (validateWithKind kinds from (if k != null then k else kindName)) node.items;

  validateWithKind =
    kinds: from: kindName: node:
    if node.__sel == "error" then
      [
        (h.errWith from node.error (
          {
            inherit (node) code;
            fix = "check the selector keys and reference types";
          }
          // (
            if node ? key then
              {
                near = h.near node.key conjKeys;
                want = conjKeys;
              }
            else
              { }
          )
        ))
      ]
    else if node.__sel == "rel" && node.arity > 1 then
      [
        (h.errWith from
          "relation `${node.rel}` has arity ${toString node.arity}; only 1-ary relations work directly as `at` (use `at.rule` for multi-column relations)"
          {
            code = "bad-selector";
            fix = "wrap multi-column relations with `at.rule ({ S, ... }: { scope = S; pos = [ ... ]; })`";
          }
        )
      ]
    else if node.__sel == "rule" then
      (self._core.datalog_ref.ruleWith null (body: {
        atom = [ (body.scope or { var = "S"; }) ];
      }) from node.fn).errors
    else if node.__sel == "where" then
      if kindName == null then
        [ ]
      else if !(kinds ? ${kindName}) then
        [
          (h.errWith from "unknown kind `${kindName}` in selector" {
            code = "unknown-kind";
            near = h.near kindName (h.names kinds);
            fix = "declare `yen.kinds.${kindName}` or use a declared kind ref";
          })
        ]
      else
        m.validateWhere kinds from kindName [ ] (kinds.${kindName}.fields or { }) node.match
    else if node.__sel == "all" then
      validateAll kinds from kindName node (knownKindIn node.items)
    else if node.__sel == "any" then
      b.concatMap (validateWithKind kinds from kindName) node.items
    else if node.__sel == "not" then
      validateWithKind kinds from kindName node.item
    else if node.__sel == "axis" then
      (if node ? of then validateWithKind kinds from null node.of else [ ])
      ++ validateWithKind kinds from (
        if node.axis == "nearest" && node ? of && node.of.__sel == "kind" then
          h.renderKind node.of.kind
        else
          null
      ) node.item
    else if node.__sel == "via" then
      if !h.isFieldRef node.field then
        [
          (h.errWith from "`at.via` requires a field ref (`yen.kinds.<k>.fields.<f>`)" {
            code = "bad-field-ref";
            fix = "pass a declared field ref instead of a string or raw value";
          })
        ]
      else
        validateWithKind kinds from (targetKindOfField kinds node) node.item
    else if node.__sel == "targetOf" then
      if !h.isFieldRef node.field then
        [
          (h.errWith from "`at.targetOf` requires a field ref (`yen.kinds.<k>.fields.<f>`)" {
            code = "bad-field-ref";
            fix = "pass a declared field ref instead of a string or raw value";
          })
        ]
      else
        validateWithKind kinds from (h.renderKind node.field.__field.kind) node.item
    else
      [ ];

  validate =
    kinds: from: kindName: sel:
    validateWithKind kinds from kindName (toAst sel);

  # Canonical JSON-safe selector key (used by Cycle Tree Driver requests — zero `throw`!)
  selKey =
    node:
    if node.__sel == "bool" then
      { b = node.val; }
    else if node.__sel == "kind" then
      { k = node.kind; }
    else if node.__sel == "instance" then
      {
        i = node.kind;
        n = node.name;
      }
    else if node.__sel == "aspect" then
      { a = node.path; }
    else if node.__sel == "kitRole" then
      {
        kr = [
          node.kit
          node.role
        ];
      }
    else if node.__sel == "assemblyRole" then
      {
        ar = [
          node.assembly
          node.role
        ];
      }
    else if node.__sel == "rel" then
      { r = node.rel; }
    else if node.__sel == "where" then
      { w = self._core.types.jsonSafe node.match; }
    else if node.__sel == "all" then
      { all = map selKey node.items; }
    else if node.__sel == "any" then
      { any = map selKey node.items; }
    else if node.__sel == "not" then
      { not = selKey node.item; }
    else if node.__sel == "axis" then
      {
        ax = node.axis;
        it = selKey node.item;
      }
      // (if node ? of then { of = selKey node.of; } else { })
    else if node.__sel == "via" then
      {
        via = h.refKey node.field;
        it = selKey node.item;
      }
    else if node.__sel == "targetOf" then
      {
        tof = h.refKey node.field;
        it = selKey node.item;
      }
    else if node.__sel == "pred" then
      { pred = node.label; }
    else if node.__sel == "rule" then
      { rule = b.attrNames (b.functionArgs node.fn); }
    else
      { err = node.code or "bad"; };

  # Fast local static evaluator for Stage 3 `spawns` (upward/data-only predicates, no downward axes).
  scopeKindKey =
    cur:
    if h.isScope cur then
      h.renderKind cur.__scope.kind
    else if h.isInstRef cur then
      h.renderKind cur.__inst.kind
    else
      "";

  kindMatches =
    tree: wantKindPath: cur:
    scopeKindKey cur != ""
    && b.elem (scopeKindKey cur) (
      tree.subtypes.${h.renderKind wantKindPath} or [ (h.renderKind wantKindPath) ]
    );

  instMatches =
    wantKind: wantName: cur:
    if h.isScope cur then
      h.renderKind cur.__scope.kind == h.renderKind wantKind && cur.__scope.name == wantName
    else if h.isInstRef cur then
      h.renderKind cur.__inst.kind == h.renderKind wantKind && cur.__inst.name == wantName
    else
      false;

  dataForNode =
    tree: cur:
    if h.isScope cur then
      tree.scopeData.${cur.__scope.id} or cur.data or { }
    else if h.isInstRef cur then
      tree.instData.${h.renderKind cur.__inst.kind}.${cur.__inst.name} or { }
    else
      { };

  viaTargets =
    tree: cur: fieldRef:
    b.concatMap
      (
        r:
        if h.isInstRef r then
          (ms: if ms != [ ] then ms else [ r ]) (
            tree.byInst.${h.renderKind r.__inst.kind}.${r.__inst.name} or [ ]
          )
        else
          [ ]
      )
      (
        h.toList (
          if h.getAt fieldRef.__field.path (dataForNode tree cur) == null then
            [ ]
          else
            h.getAt fieldRef.__field.path (dataForNode tree cur)
        )
      );

  evalStaticWith =
    tree: env: cur: sel:
    if sel.__sel == "bool" then
      sel.val
    else if sel.__sel == "kind" then
      kindMatches tree sel.kind cur
    else if sel.__sel == "instance" then
      instMatches sel.kind sel.name cur
    else if sel.__sel == "where" then
      m.evalWhere tree env cur sel
    else if sel.__sel == "all" then
      b.all (evalStaticWith tree env cur) sel.items
    else if sel.__sel == "any" then
      b.any (evalStaticWith tree env cur) sel.items
    else if sel.__sel == "not" then
      !(evalStaticWith tree env cur sel.item)
    else if sel.__sel == "axis" && (h.isScope cur || cur ? parent || cur ? rup) then
      if sel.axis == "parent" then
        cur.parent != null && evalStaticWith tree env cur.parent sel.item
      else if sel.axis == "under" then
        b.any (s: evalStaticWith tree env s sel.item) (b.tail cur.rup)
      else if sel.axis == "nearest" then
        (found: found != null && evalStaticWith tree env found sel.item) (
          h.first (s: evalStaticWith tree env s sel.of) (cur.rup or [ ])
        )
      else
        false
    else if sel.__sel == "via" then
      b.any (tg: evalStaticWith tree env tg sel.item) (viaTargets tree cur sel.field)
    else if sel.__sel == "pred" then
      sel.fn (if h.isScope cur then (tree.scopeView.${cur.__scope.id} or cur) else cur) == true
    else
      false;

  evalStatic =
    tree: scope: sel:
    evalStaticWith tree { self = scope; } scope (toAst sel);
in
{
  inherit
    any
    none
    all
    anyOf
    not
    kind
    where
    parent
    under
    nearest
    child
    has
    sibling
    via
    targetOf
    pred
    rule
    isSelector
    toAst
    attachMethods
    fold
    hasDownward
    refsOf
    validate
    selKey
    evalStatic
    conjKeys
    ;
  inherit (m)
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
    ;
  self = m.selfRef;
}
