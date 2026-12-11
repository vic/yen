# Built-in sink and field reducers. Every reducer returns `{ value; errors; }`.
self:
let
  b = builtins;
  h = self._core.helpers;

  list = elems: {
    value = map (e: e.value) elems;
    errors = [ ];
  };

  set = elems: {
    value = h.uniq (map (e: e.value) elems);
    errors = [ ];
  };

  flatBad = e: !b.isList e.value;
  flat = elems: {
    value = b.concatMap (e: if b.isList e.value then e.value else [ ]) elems;
    errors = map (
      e:
      h.errWith e.origin "reduce.flat expects a list element" {
        code = "reduce-type";
        inherit (e) from;
        got = b.typeOf e.value;
        fix = "return a list `[ ... ]` or use `yen.many`";
      }
    ) (b.filter flatBad elems);
  };

  last = elems: {
    value = if elems == [ ] then null else (b.elemAt elems (b.length elems - 1)).value;
    errors = [ ];
  };

  one =
    elems:
    if b.length elems == 1 then
      {
        inherit (b.head elems) value;
        errors = [ ];
      }
    else
      {
        value = if elems == [ ] then null else (b.head elems).value;
        errors = [
          (h.errWith (if elems == [ ] then "<none>" else (b.head elems).origin)
            "one: got ${toString (b.length elems)} element(s)"
            {
              code = "one";
              want = 1;
              got = b.length elems;
              origins = map (e: e.origin) elems;
              fix = "ensure exactly one aspect provides an element for this sink";
            }
          )
        ];
      };

  maybe =
    elems:
    if b.length elems <= 1 then
      {
        value = if elems == [ ] then null else (b.head elems).value;
        errors = [ ];
      }
    else
      {
        inherit (b.head elems) value;
        errors = [
          (h.errWith (b.head elems).origin "maybe: got ${toString (b.length elems)} elements" {
            code = "maybe";
            max = 1;
            got = b.length elems;
            origins = map (e: e.origin) elems;
            fix = "provide at most one element for this sink";
          })
        ];
      };

  # Recursive attrset merge where conflicting leaves emit `merge-conflict` (never silent overwrite).
  mergePair =
    path: lhs: rhs:
    if lhs.hasVal && h.isPlainAttrs lhs.value && h.isPlainAttrs rhs.value then
      mergeAttrsAcc path lhs rhs
    else if !lhs.hasVal then
      {
        hasVal = true;
        inherit (rhs) origin from value;
        errors = [ ];
      }
    else if h.same lhs.value rhs.value then
      lhs // { errors = [ ]; }
    else
      lhs
      // {
        errors = [
          (h.errWith rhs.origin "conflicting values at `${h.renderKind path}`" {
            code = "merge-conflict";
            inherit path;
            inherit (rhs) from;
            origins = [
              lhs.origin
              rhs.origin
            ];
            fix = "use distinct keys or resolve with `reduce.layers` / `reduce.last`";
          })
        ];
      };

  mergeKeyWith = acc: k: res: {
    hasVal = true;
    inherit (acc) origin from;
    value = acc.value // {
      ${k} = res.value;
    };
    meta = acc.meta // {
      ${k} = res // {
        errors = [ ];
      };
    };
    errors = acc.errors ++ res.errors;
  };

  mergeKeyStep =
    path: acc: k: lhs: rhs:
    mergeKeyWith acc k (mergePair (path ++ [ k ]) lhs rhs);

  mergeAttrsAcc =
    path: lhs: rhs:
    b.foldl'
      (
        acc: k:
        mergeKeyStep path acc k
          (
            if (lhs.meta or { }) ? ${k} then
              lhs.meta.${k}
            else if lhs.value ? ${k} then
              {
                hasVal = true;
                value = lhs.value.${k};
                inherit (lhs) origin from;
                errors = [ ];
              }
            else
              {
                hasVal = false;
                errors = [ ];
              }
          )
          {
            hasVal = true;
            value = rhs.value.${k};
            inherit (rhs) origin from;
          }
      )
      {
        hasVal = true;
        inherit (lhs)
          value
          origin
          from
          errors
          ;
        meta = lhs.meta or { };
      }
      (h.names rhs.value);

  mergeStep =
    acc: e:
    if !h.isPlainAttrs e.value then
      {
        inherit (acc)
          value
          meta
          origin
          from
          ;
        errors = acc.errors ++ [
          (h.errWith e.origin "reduce.merge expects an attribute set" {
            code = "reduce-type";
            inherit (e) from;
            got = b.typeOf e.value;
            fix = "emit `{ ... }` instead of a non-attrset value";
          })
        ];
      }
    else
      mergeAttrsAcc [ ] acc {
        inherit (e) value origin from;
      };

  mergeResult = res: { inherit (res) value errors; };
  merge =
    elems:
    mergeResult (
      b.foldl' mergeStep {
        value = { };
        meta = { };
        origin = "";
        from = "";
        errors = [ ];
      } elems
    );

  deepMergePair =
    lhs: rhs:
    if h.isPlainAttrs lhs && h.isPlainAttrs rhs then
      lhs // b.mapAttrs (k: v: if lhs ? ${k} then deepMergePair lhs.${k} v else v) rhs
    else if b.isList lhs && b.isList rhs then
      lhs ++ rhs
    else
      rhs;

  deepMerge = elems: {
    value = b.foldl' (acc: e: deepMergePair acc e.value) { } elems;
    errors = [ ];
  };

  # Keyed collection: accepts list items (keyed by `keyFn item`) or attrset entries.
  keyedPairsOf =
    keyFn: e:
    if b.isList e.value then
      map (v: {
        key = toString (keyFn v);
        value = v;
        inherit (e) origin from;
      }) e.value
    else if h.isPlainAttrs e.value then
      h.mapAttrsToList (k: v: {
        key = toString (keyFn {
          name = k;
          value = v;
        });
        value = v;
        inherit (e) origin from;
      }) e.value
    else
      [
        {
          bad = h.errWith e.origin "reduce.keyed expects a list or attrset" {
            code = "reduce-type";
            inherit (e) from;
            got = b.typeOf e.value;
            fix = "emit a list or attribute set";
          };
        }
      ];

  keyedStep =
    acc: item:
    if item ? bad then
      acc // { errors = acc.errors ++ [ item.bad ]; }
    else if !(acc.seen ? ${item.key}) then
      {
        value = acc.value // {
          ${item.key} = item.value;
        };
        seen = acc.seen // {
          ${item.key} = item.origin;
        };
        inherit (acc) errors;
      }
    else if h.same acc.value.${item.key} item.value then
      acc
    else
      acc
      // {
        errors = acc.errors ++ [
          (h.errWith item.origin "duplicate key `${item.key}` in reduce.keyed" {
            code = "key-conflict";
            inherit (item) key;
            origins = [
              acc.seen.${item.key}
              item.origin
            ];
            fix = "give each item a unique key or ensure identical definitions";
          })
        ];
      };

  keyedResult = res: { inherit (res) value errors; };
  keyed =
    keyFn: elems:
    keyedResult (
      b.foldl' keyedStep {
        value = { };
        seen = { };
        errors = [ ];
      } (b.concatMap (keyedPairsOf keyFn) elems)
    );

  # Ranked layers: higher `rank` wins per leaf path; equal-rank conflict emits `layer-conflict`.
  layerLeaf =
    path: lhs: rhs:
    if lhs == null then
      {
        inherit (rhs) val rank origin;
        errors = [ ];
      }
    else if rhs.rank > lhs.rank then
      {
        inherit (rhs) val rank origin;
        errors = [ ];
      }
    else if lhs.rank > rhs.rank then
      lhs // { errors = [ ]; }
    else if h.same lhs.val rhs.val then
      lhs // { errors = [ ]; }
    else
      lhs
      // {
        errors = [
          (h.errWith rhs.origin
            "equal-rank layer conflict at `${h.renderKind path}` (rank ${toString rhs.rank})"
            {
              code = "layer-conflict";
              inherit path;
              inherit (rhs) rank;
              origins = [
                lhs.origin
                rhs.origin
              ];
              fix = "assign distinct ranks or remove one conflicting layer";
            }
          )
        ];
      };

  layerKeyWith = acc: k: rhs: res: {
    val = acc.val // {
      ${k} = res.val;
    };
    meta = acc.meta // {
      ${k} = res // {
        errors = [ ];
      };
    };
    inherit (rhs) rank origin;
    errors = acc.errors ++ res.errors;
  };

  layerSetNode =
    path: lhs: rhs:
    if lhs != null && h.isPlainAttrs lhs.val && h.isPlainAttrs rhs.val then
      b.foldl'
        (
          acc: k:
          layerKeyWith acc k rhs (
            layerSetNode (path ++ [ k ]) (acc.meta.${k} or null) {
              inherit (rhs) rank origin;
              val = rhs.val.${k};
            }
          )
        )
        {
          inherit (lhs)
            val
            rank
            origin
            errors
            ;
          meta = lhs.meta or { };
        }
        (h.names rhs.val)
    else if h.isPlainAttrs rhs.val && lhs == null then
      {
        inherit (rhs) val rank origin;
        meta = b.mapAttrs (
          k: v:
          layerSetNode (path ++ [ k ]) null {
            inherit (rhs) rank origin;
            val = v;
          }
        ) rhs.val;
        errors = [ ];
      }
    else
      layerLeaf path lhs rhs;

  unwrapLayer =
    e:
    if b.isAttrs e.value && e.value ? set then
      {
        rank = e.value.rank or 0;
        val = e.value.set;
        inherit (e) origin;
      }
    else
      {
        rank = 0;
        val = e.value;
        inherit (e) origin;
      };

  layersStep =
    acc: e:
    if !h.isPlainAttrs e.value || (e.value ? set && !h.isPlainAttrs e.value.set) then
      acc
      // {
        errors = acc.errors ++ [
          (h.errWith e.origin "reduce.layers expects `{ rank?; set; }` or an attrset" {
            code = "reduce-type";
            inherit (e) from;
            fix = "emit `{ rank = 10; set = { ... }; }` or `{ ... }`";
          })
        ];
      }
    else
      layerSetNode [ ] acc (unwrapLayer e);

  layersResult = raw: {
    value = raw.val;
    inherit (raw) errors;
  };
  layers =
    elems:
    layersResult (
      b.foldl' layersStep {
        val = { };
        meta = { };
        rank = -1000000;
        origin = "";
        errors = [ ];
      } elems
    );

  elements = elems: {
    value = map (e: {
      inherit (e)
        from
        aspect
        origin
        value
        ;
    }) elems;
    errors = [ ];
  };

  moduleEntry =
    e:
    if b.isAttrs e.value && e.value ? key && e.value ? imports then
      e.value
    else
      {
        key = "${e.origin}${
          if (e.sink or "") == "" then "" else ":${e.sink}"
        }#${toString (e.multiIdx or 0)}@${e.from}";
        imports = [ e.value ];
      };

  dedupModKeys = ms: h.uniqBy (m: if b.isAttrs m && m ? key then toString m.key else "") ms;

  modules = elems: {
    value = dedupModKeys (map moduleEntry elems);
    errors = [ ];
  };

  evalWith =
    extraArgs: val:
    if !(h.isCallable val) then
      val
    else
      (
        fArgs:
        if fArgs == { } then
          val extraArgs
        else
          (
            unknown:
            if b.any (k: unknown.${k} == false) (b.attrNames unknown) then
              {
                __functor = _: rest: evalWith (b.intersectAttrs fArgs extraArgs // rest) val;
                __functionArgs = unknown;
              }
            else
              val (b.intersectAttrs fArgs extraArgs)
          )
            (b.removeAttrs fArgs (h.names extraArgs))
      )
        (h.fnArgs val);
in
{
  inherit
    list
    set
    flat
    one
    maybe
    last
    merge
    deepMerge
    keyed
    layers
    elements
    modules
    evalWith
    ;
}
