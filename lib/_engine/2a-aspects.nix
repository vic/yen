# Stage 2a: Aspect extraction, nested aspect namespaces, multi-file merging,
# `on` child-aspect desugaring, kind-owned aspects, and static `at` validation.
self:
let
  b = builtins;
  h = self._core.helpers;
  s = self._core.select;
  t = self._core.types;

  aspectMetaKeys = [
    "at"
    "use"
    "drop"
    "settings"
    "set"
    "on"
    "invariant"
    "errors"
    "cycle"
    "wrap"
    "emit"
    "aspects"
  ];

  strictAspectMetaKeys = [
    "at"
    "use"
    "drop"
    "settings"
    "cycle"
    "wrap"
    "emit"
    "invariant"
    "errors"
    "aspects"
  ];

  # Exclude `settings` deeper than depth 0 because NixOS/HM sink values commonly nest `programs.<p>.settings`.
  deepStrictMetaKeys = [
    "at"
    "use"
    "drop"
    "cycle"
    "wrap"
    "emit"
    "invariant"
    "errors"
    "aspects"
  ];

  reservedAspectRefKeys = [
    "__aspect"
    "_key"
    "path"
    "bind"
    "__functor"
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
  ];

  # First-class AspectRef: fluent selector methods + `.bind` / `__functor` for settings binding + child sub-aspects!
  mkAspectRef =
    path: subMap:
    (
      ref:
      s.attachMethods (
        ref
        // {
          bind = settings: {
            __yenBind = ref;
            inherit settings;
          };
          __functor = _: settings: {
            __yenBind = ref;
            inherit settings;
          };
        }
      )
      // b.removeAttrs subMap reservedAspectRefKeys
    )
      {
        __aspect = {
          inherit path;
        };
        _key = "aspect:${h.renderKind path}";
        inherit path;
      };

  hasExplicitChildAspectAt =
    depth: raw:
    h.isPlainAttrs raw
    && (
      b.any (k: b.elem k (if depth == 0 then strictAspectMetaKeys else deepStrictMetaKeys)) (h.names raw)
      || b.any (k: hasExplicitChildAspectAt (depth + 1) raw.${k}) (h.names raw)
    );

  hasExplicitChildAspect = hasExplicitChildAspectAt 0;

  hasDirectAspectMeta =
    raw:
    h.isPlainAttrs raw
    && (
      b.any (k: b.elem k strictAspectMetaKeys) (h.names raw)
      || (raw ? set && (b.isList raw.set || (b.isAttrs raw.set && raw.set ? __yenBind)))
      || (raw ? on && (b.isList raw.on || (b.isAttrs raw.on && !(hasExplicitChildAspect raw.on))))
    );

  classifyNodeStyleBSubs =
    allSinkNames: raw:
    if !h.isPlainAttrs raw || hasDirectAspectMeta raw then
      [ ]
    else
      b.filter (
        k:
        if b.elem k allSinkNames || k == "set" || k == "on" then hasExplicitChildAspect raw.${k} else true
      ) (h.names raw);

  # Classify a list of module nodes at the same aspect path into:
  # - `subNames`: child sub-aspect names declared via Style A (`aspects.<k>`) or Style B (`<k>` namespace)
  # - `isSelf`: whether this path itself is an aspect rather than a pure namespace group
  classifyAspectNodes =
    allSinkNames: nodes:
    (
      subNames:
      (isSelf: {
        inherit subNames isSelf;
      })
        (
          b.any (
            n:
            !h.isPlainAttrs n
            || n == { }
            || hasDirectAspectMeta n
            || b.any (k: !(b.elem k subNames) && b.elem k allSinkNames) (h.names n)
          ) nodes
        )
    )
      (
        h.uniq (
          b.concatMap (
            n:
            (if h.isPlainAttrs n && b.isAttrs (n.aspects or null) then h.names n.aspects else [ ])
            ++ classifyNodeStyleBSubs allSinkNames n
          ) nodes
        )
      );

  # Step `nodes` along one child aspect segment `seg` (supports both Style A `aspects.<seg>` and Style B `<seg>`).
  stepAspectNodes =
    allSinkNames: subNames: nodes: seg:
    b.concatMap (
      n:
      (
        if
          h.isPlainAttrs n
          && b.isAttrs (n.aspects or null)
          && n.aspects ? ${seg}
          && b.isAttrs n.aspects.${seg}
        then
          [ n.aspects.${seg} ]
        else
          [ ]
      )
      ++ (
        if
          h.isPlainAttrs n
          && !(hasDirectAspectMeta n)
          && !(b.any (k: !(b.elem k subNames) && b.elem k allSinkNames) (h.names n))
          && n ? ${seg}
          && b.isAttrs n.${seg}
        then
          [ n.${seg} ]
        else
          [ ]
      )
    ) nodes;

  collectStyleAChildren =
    allSinkNames: allNodes: subNames: origin: fileIdx: prefix: tree:
    if !(tree ? aspects) then
      {
        frags = [ ];
        errors = [ ];
      }
    else if !h.isPlainAttrs tree.aspects then
      {
        frags = [ ];
        errors = [
          (h.errWith origin "aspect `${h.renderKind prefix}`: `aspects` must be an attrset of child aspects" {
            code = "unknown-sink";
            aspect = h.renderKind prefix;
            sink = "aspects";
            fix = "declare `aspects.<name> = { ... };` as an attrset";
          })
        ];
      }
    else
      b.foldl'
        (
          acc: k:
          (sub: {
            frags = acc.frags ++ sub.frags;
            errors = acc.errors ++ sub.errors;
          })
            (
              collectModuleAspects allSinkNames (stepAspectNodes allSinkNames subNames allNodes
                k
              ) origin fileIdx (prefix ++ [ k ]) tree.aspects.${k}
            )
        )
        {
          frags = [ ];
          errors = [ ];
        }
        (h.names tree.aspects);

  # Collect raw per-file aspect fragments at path `prefix` from a single module's `aspects` tree.
  collectModuleAspects =
    allSinkNames: allNodes: origin: fileIdx: prefix: tree:
    if prefix == [ ] then
      b.foldl'
        (
          acc: k:
          (sub: {
            frags = acc.frags ++ sub.frags;
            errors = acc.errors ++ sub.errors;
          })
            (
              collectModuleAspects allSinkNames (b.concatMap (
                n: if n ? ${k} && b.isAttrs n.${k} then [ n.${k} ] else [ ]
              ) allNodes) origin fileIdx [ k ] tree.${k}
            )
        )
        {
          frags = [ ];
          errors = [ ];
        }
        (h.names tree)
    else if !h.isPlainAttrs tree then
      (badKey: {
        frags = [ ];
        errors = [
          (h.errWith origin
            "aspect `${h.renderKind prefix}`: unknown sink or invalid aspect entry `${badKey}`"
            {
              code = "unknown-sink";
              aspect = h.renderKind (if b.length prefix > 1 then h.take (b.length prefix - 1) prefix else prefix);
              sink = badKey;
              near = h.near badKey (allSinkNames ++ aspectMetaKeys);
              want = allSinkNames;
              fix = "declare an aspect with valid sinks/keys, or an empty `{ }` tag aspect";
            }
          )
        ];
      })
        (b.elemAt prefix (b.length prefix - 1))
    else
      (
        cls:
        if
          tree == { }
          || hasDirectAspectMeta tree
          || b.any (k: !(b.elem k cls.subNames) && b.elem k allSinkNames) (h.names tree)
        then
          (subRes: {
            frags = [
              {
                path = prefix;
                key = h.renderKind prefix;
                inherit origin fileIdx;
                body = tree;
              }
            ]
            ++ subRes.frags;
            inherit (subRes) errors;
          })
            (collectStyleAChildren allSinkNames allNodes cls.subNames origin fileIdx prefix tree)
        else
          b.foldl'
            (
              acc: k:
              (sub: {
                frags = acc.frags ++ sub.frags;
                errors = acc.errors ++ sub.errors;
              })
                (
                  collectModuleAspects allSinkNames (stepAspectNodes allSinkNames cls.subNames allNodes
                    k
                  ) origin fileIdx (prefix ++ [ k ]) tree.${k}
                )
            )
            {
              frags = [ ];
              errors = [ ];
            }
            (h.names tree)
      )
        (classifyAspectNodes allSinkNames allNodes);

  # Shallow namespace tree builder for lazy `refEnv.aspects` (NEVER forces RHS values!)
  shallowAspectTreeAtWith =
    allSinkNames: nodes: path:
    (
      cls:
      (subMap: if path != [ ] && cls.isSelf then mkAspectRef path subMap else subMap) (
        h.genAttrs cls.subNames (
          k:
          shallowAspectTreeAtWith allSinkNames (stepAspectNodes allSinkNames cls.subNames nodes k) (
            path ++ [ k ]
          )
        )
      )
    )
      (classifyAspectNodes allSinkNames nodes);

  shallowAspectTreeAt =
    allSinkNames: mods: path:
    (
      rootNodes:
      if path == [ ] then
        h.genAttrs (h.uniq (b.concatMap h.names rootNodes)) (
          k:
          shallowAspectTreeAtWith allSinkNames (b.concatMap (
            n: if n ? ${k} && b.isAttrs n.${k} then [ n.${k} ] else [ ]
          ) rootNodes) [ k ]
        )
      else
        (
          headSeg: tailPath:
          shallowAspectTreeAtWith allSinkNames (b.foldl'
            (
              curNodes: seg:
              (cls: stepAspectNodes allSinkNames cls.subNames curNodes seg) (
                classifyAspectNodes allSinkNames curNodes
              )
            )
            (b.concatMap (
              n: if n ? ${headSeg} && b.isAttrs n.${headSeg} then [ n.${headSeg} ] else [ ]
            ) rootNodes)
            tailPath
          ) path
        )
          (b.head path)
          (b.tail path)
    )
      (b.filter b.isAttrs (map (m: m.yen.aspects or null) mods));

  # Merge settings schemas across multiple fragments recursively (`t.isType` leaves; `two-answers` on clash).
  mergeSettingsNode =
    key: origin: path: lhs: rhs:
    if !(t.isType lhs) && !(t.isType rhs) && h.isPlainAttrs lhs && h.isPlainAttrs rhs then
      b.foldl'
        (
          acc: sk:
          if acc.schema ? ${sk} then
            (sub: {
              schema = acc.schema // {
                ${sk} = sub.schema;
              };
              errors = acc.errors ++ sub.errors;
            })
              (mergeSettingsNode key origin (path ++ [ sk ]) acc.schema.${sk} rhs.${sk})
          else
            acc
            // {
              schema = acc.schema // {
                ${sk} = rhs.${sk};
              };
            }
        )
        {
          schema = lhs;
          errors = [ ];
        }
        (h.names rhs)
    else if h.same lhs rhs then
      {
        schema = lhs;
        errors = [ ];
      }
    else
      {
        schema = lhs;
        errors = [
          (h.errWith origin "aspect `${key}`: conflicting `settings.${h.renderKind path}` declarations" {
            code = "two-answers";
            path = [
              "aspects"
              key
              "settings"
            ]
            ++ path;
            fix = "declare `settings.${h.renderKind path}` once";
          })
        ];
      };

  mergeSettingsFrags =
    key: frags:
    b.foldl'
      (
        acc: f:
        if !(f.body ? settings) then
          acc
        else if !b.isAttrs f.body.settings then
          acc
          // {
            errors = acc.errors ++ [
              (h.errWith f.origin "aspect `${key}`: `settings` must be an attrset of types" {
                code = "bad-settings";
                fix = "write `settings.<name> = types.<type>;`";
              })
            ];
          }
        else
          (res: {
            inherit (res) schema;
            errors = acc.errors ++ res.errors;
          })
            (mergeSettingsNode key f.origin [ ] acc.schema f.body.settings)
      )
      {
        schema = { };
        errors = [ ];
      }
      frags;

  normDropEntry =
    d:
    if b.isAttrs d && (d ? self || d ? subtree) then
      {
        self = h.toList (d.self or [ ]);
        subtree = h.toList (d.subtree or [ ]);
      }
    else
      {
        self = h.toList d;
        subtree = [ ];
      };

  # Combine all multi-file fragments of one aspect into one canonical Aspect record.
  combineAspect =
    kinds: allSinkNames: key: frags:
    (
      path:
      (
        atList:
        (
          mergedAt:
          (
            settingsRes:
            (
              sinkEntries:
              (
                badSinkErrs:
                (invErrs: atErrs: collisionErrs: {
                  inherit path key;
                  ref = mkAspectRef path { };
                  at = mergedAt;
                  hasExplicitAt = atList != [ ];
                  use = b.concatMap (f: h.toList (f.body.use or [ ])) frags;
                  dropSelf = b.concatMap (f: (normDropEntry (f.body.drop or [ ])).self) frags;
                  dropSubtree = b.concatMap (f: (normDropEntry (f.body.drop or [ ])).subtree) frags;
                  set = b.concatMap (f: h.toList (f.body.set or [ ])) frags;
                  settingsSchema = settingsRes.schema;
                  invariants = b.concatMap (
                    f: if f.body ? invariant then b.filter b.isFunction (h.toList f.body.invariant) else [ ]
                  ) frags;
                  cycles = b.concatMap (
                    f:
                    if f.body ? cycle then
                      [
                        {
                          fn = f.body.cycle;
                          inherit (f) origin fileIdx;
                        }
                      ]
                    else
                      [ ]
                  ) frags;
                  wraps = b.concatMap (f: h.toList (f.body.wrap or [ ])) frags;
                  errorsElems = b.concatMap (
                    f:
                    if f.body ? errors then
                      [
                        {
                          value = f.body.errors;
                          inherit (f) origin fileIdx;
                        }
                      ]
                    else
                      [ ]
                  ) frags;
                  emits = b.concatMap (
                    f:
                    if f.body ? emit then
                      map (e: {
                        value = e;
                        inherit (f) origin fileIdx;
                      }) (h.toList f.body.emit)
                    else
                      [ ]
                  ) frags;
                  sinks = sinkEntries;
                  origins = h.uniq (map (f: f.origin) frags);
                  onList = b.concatMap (
                    f:
                    if f.body ? on then
                      [
                        {
                          on = f.body.on;
                          inherit (f) origin fileIdx;
                        }
                      ]
                    else
                      [ ]
                  ) frags;
                  errors = settingsRes.errors ++ badSinkErrs ++ atErrs ++ invErrs ++ collisionErrs;
                })
                  (b.concatMap (
                    f:
                    if !(f.body ? invariant) then
                      [ ]
                    else
                      (
                        xs:
                        h.optional (xs == [ ] || !b.all b.isFunction xs) (
                          h.errWith f.origin
                            "aspect `${key}`: `invariant` must be a rule function `{ H, ... }: { bad = H; pos = [ ... ]; }` or list of them"
                            {
                              code = "invariant-data";
                              aspect = key;
                              path = [
                                "aspects"
                                key
                                "invariant"
                              ];
                              fix = "write `invariant = { H, ... }: { bad = H; pos = [ ... ]; };`";
                            }
                        )
                      )
                        (h.toList f.body.invariant)
                  ) frags)
                  (b.concatMap (f: if f.body ? at then s.validate kinds f.origin null f.body.at else [ ]) frags)
                  (
                    if
                      b.length path > 1
                      && !(b.elem "__on" path)
                      && !(h.hasPrefix "__kind" (b.head path))
                      && !(h.hasPrefix "kit:" (b.head path))
                      && !(h.hasPrefix "_kit:" (b.head path))
                    then
                      map (
                        seg:
                        h.errWith (b.head frags).origin
                          "aspect `${key}`: sub-aspect name `${seg}` collides with `AspectRef` method/field `${seg}`"
                          {
                            code = "name-collision";
                            aspect = key;
                            fix = "rename sub-aspect `${seg}`";
                          }
                      ) (b.filter (seg: b.elem seg reservedAspectRefKeys) (b.tail path))
                    else
                      [ ]
                  )
              )
                (
                  b.concatMap (
                    f:
                    map (
                      k:
                      h.errWith f.origin "aspect `${key}`: unknown sink or key `${k}`" {
                        code = "unknown-sink";
                        aspect = key;
                        sink = k;
                        near = h.near k (allSinkNames ++ aspectMetaKeys);
                        want = allSinkNames;
                        fix = "declare sink `${k}` on a kind or fix the typo";
                      }
                    ) (b.filter (k: !(b.elem k aspectMetaKeys) && !(b.elem k allSinkNames)) (h.names f.body))
                  ) frags
                )
            )
              (
                b.concatMap (
                  f:
                  b.concatMap (
                    k:
                    if b.elem k allSinkNames then
                      [
                        {
                          sink = k;
                          value = f.body.${k};
                          inherit (f) origin fileIdx;
                        }
                      ]
                    else
                      [ ]
                  ) (h.names f.body)
                ) frags
              )
          )
            (mergeSettingsFrags key frags)
        )
          (if atList == [ ] then s.none else s.anyOf atList)
      )
        (b.concatMap (f: if f.body ? at then [ f.body.at ] else [ ]) frags)
    )
      (b.head frags).path;

  # Desugar `on` clauses (`on.<kindName> = body` or `on = [ { at; ... } ]`) into owned child aspects!
  desugarOnEntry =
    kinds: allSinkNames: parentAsp: entry:
    if b.isList entry.on then
      b.genList (
        i:
        (
          item:
          (
            childPath:
            combineAspect kinds allSinkNames (h.renderKind childPath) [
              {
                path = childPath;
                key = h.renderKind childPath;
                inherit (entry) origin fileIdx;
                body = item // {
                  at = (s.toAst (item.at or s.any)).under parentAsp.ref;
                };
              }
            ]
          )
            (
              parentAsp.path
              ++ [
                "__on"
                (toString i)
              ]
            )
        )
          (b.elemAt entry.on i)
      ) (b.length entry.on)
    else if b.isAttrs entry.on then
      h.mapAttrsToList (
        kName: body:
        (
          childPath:
          if !(kinds ? ${kName}) then
            combineAspect kinds allSinkNames (h.renderKind childPath) [
              {
                path = childPath;
                key = h.renderKind childPath;
                inherit (entry) origin fileIdx;
                body = {
                  at = s.none;
                };
              }
            ]
            // {
              errors = [
                (h.errWith entry.origin "aspect `${parentAsp.key}`: `on.${kName}` refers to unknown kind `${kName}`"
                  {
                    code = "unknown-kind";
                    near = h.near kName (h.names kinds);
                    want = h.names kinds;
                    fix = "use a declared kind name in `on.<kind>`";
                  }
                )
              ];
            }
          else
            combineAspect kinds allSinkNames (h.renderKind childPath) [
              {
                path = childPath;
                key = h.renderKind childPath;
                inherit (entry) origin fileIdx;
                body = body // {
                  at =
                    (
                      baseAt:
                      if body ? at then
                        s.all [
                          baseAt
                          body.at
                        ]
                      else
                        baseAt
                    )
                      (
                        s.all [
                          (s.kind { __kind = kinds.${kName}.path; })
                          (s.under parentAsp.ref)
                        ]
                      );
                };
              }
            ]
        )
          (
            parentAsp.path
            ++ [
              "__on"
              kName
            ]
          )
      ) entry.on
    else
      [ ];

  # Collect kind-owned aspects (`yen.kinds.<K>.aspects.<name>`, defaulting `at = kinds.<K>`).
  kindOwnedFrags =
    kinds:
    b.concatLists (
      h.mapAttrsToList (
        kKey: kd:
        h.mapAttrsToList (aName: body: {
          path = [
            "__kind"
            kKey
            aName
          ];
          key = h.renderKind [
            "__kind"
            kKey
            aName
          ];
          origin = "kind:${kKey}.aspects.${aName}";
          fileIdx = 0;
          body = if b.isAttrs body then body // { at = body.at or (s.kind { __kind = kd.path; }); } else { };
        }) (kd.aspects or { })
      ) kinds
    );

  # Collect kind-level `use`/`drop`/`set`/`on` as an implicit kind-owned aspect if any is non-empty!
  kindDefaultFrags =
    kinds:
    b.concatLists (
      h.mapAttrsToList (
        kKey: kd:
        if kd.use == [ ] && kd.drop == [ ] && kd.set == [ ] && kd.on == { } && kd.on != [ ] then
          [ ]
        else if kd.use == [ ] && kd.drop == [ ] && kd.set == [ ] && (kd.on == { } || kd.on == [ ]) then
          [ ]
        else
          [
            {
              path = [
                "__kindDefault"
                kKey
              ];
              key = h.renderKind [
                "__kindDefault"
                kKey
              ];
              origin = "kind:${kKey}";
              fileIdx = 0;
              body = {
                at = s.kind { __kind = kd.path; };
                inherit (kd)
                  use
                  drop
                  set
                  on
                  ;
              };
            }
          ]
      ) kinds
    );

  expandOnAll =
    kinds: allSinkNames: aspMap:
    (
      children:
      aspMap
      // b.listToAttrs (
        map (cAsp: {
          name = cAsp.key;
          value = cAsp;
        }) children
      )
    )
      (
        b.concatLists (
          h.mapAttrsToList (_: a: b.concatMap (desugarOnEntry kinds allSinkNames a) a.onList) aspMap
        )
      );

  extractAspectsWith =
    extraFrags: mods: kinds: allSinkNames:
    (
      allRootNodes:
      (
        modCollected:
        (
          rawFrags:
          (
            grouped:
            (
              baseAspects:
              (allAspects: {
                aspects = allAspects;
                errors =
                  b.concatMap (x: x.errors) modCollected
                  ++ b.concatLists (h.mapAttrsToList (_: a: a.errors) allAspects);
              })
                (expandOnAll kinds allSinkNames baseAspects)
            )
              (b.mapAttrs (combineAspect kinds allSinkNames) grouped)
          )
            (b.groupBy (f: f.key) rawFrags)
        )
          (
            b.concatMap (x: x.frags) modCollected
            ++ kindOwnedFrags kinds
            ++ kindDefaultFrags kinds
            ++ extraFrags
          )
      )
        (
          map (
            m:
            if b.isAttrs (m.yen.aspects or null) then
              collectModuleAspects allSinkNames allRootNodes m.origin m.idx [ ] m.yen.aspects
            else
              {
                frags = [ ];
                errors = [ ];
              }
          ) mods
        )
    )
      (b.filter b.isAttrs (map (m: m.yen.aspects or null) mods));

  extractAspects = extractAspectsWith [ ];
in
{
  inherit
    aspectMetaKeys
    mkAspectRef
    shallowAspectTreeAt
    extractAspectsWith
    extractAspects
    ;
}
