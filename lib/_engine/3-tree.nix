# Stage 3: Stratified instance data evaluation, typed field checks & `derive`,
# `spawns` & nested-kind scope tree expansion, and EDB fact extraction for Datalog.
self:
let
  b = builtins;
  h = self._core.helpers;
  t = self._core.types;
  s = self._core.select;
  d2 = self._engine."2-declare";

  # Reserved instance meta keys (allowed alongside declared `fields` & nested child kinds)
  instMetaKeys = [
    "use"
    "drop"
    "set"
    "order"
  ];

  # ── Stage 3a: Typed instance data resolution (runs strictly BEFORE `spawns`) ──
  evalFieldNode =
    subtypes: from: path: selfInst: schemaNode: rawVal: hasRaw:
    if t.isType schemaNode then
      (
        ty:
        (
          resolved:
          if !resolved.present then
            {
              value = null;
              errors = [
                (h.errWith from "missing required field `${h.renderKind path}`" {
                  code = "missing-field";
                  inherit path;
                  want = ty.desc;
                  fix = "set `${h.renderKind path}` on `${from}`";
                })
              ];
            }
          else
            {
              inherit (resolved) value;
              errors = t.checkWith subtypes from path ty resolved.value;
            }
        )
          (
            if hasRaw then
              {
                present = true;
                value = rawVal;
              }
            else if ty.deriveFn != null then
              {
                present = true;
                value = ty.deriveFn selfInst;
              }
            else if ty.hasDefault then
              {
                present = true;
                value = ty.default;
              }
            else
              {
                present = false;
                value = null;
              }
          )
      )
        (t.toType schemaNode)
    else if h.isPlainAttrs schemaNode then
      if hasRaw && !h.isPlainAttrs rawVal then
        {
          value = { };
          errors = [
            (h.errWith from "field group `${h.renderKind path}` must be an attrset" {
              code = "type-mismatch";
              inherit path;
              got = b.typeOf rawVal;
              fix = "supply an attribute set for `${h.renderKind path}`";
            })
          ];
        }
      else
        (
          rawObj:
          (
            unknownErrs:
            b.foldl'
              (
                acc: k:
                (sub: {
                  value = acc.value // {
                    ${k} = sub.value;
                  };
                  errors = acc.errors ++ sub.errors;
                })
                  (
                    evalFieldNode subtypes from (path ++ [ k ]) selfInst schemaNode.${k} (rawObj.${k} or null) (
                      rawObj ? ${k}
                    )
                  )
              )
              {
                value = { };
                errors = unknownErrs;
              }
              (h.names schemaNode)
          )
            (
              map (
                k:
                h.errWith from "unknown field `${h.renderKind (path ++ [ k ])}`" {
                  code = "unknown-field";
                  path = path ++ [ k ];
                  near = h.near k (h.names schemaNode);
                  want = h.names schemaNode;
                  fix = "declare the field in `yen.kinds.<kind>.fields` or fix the typo";
                }
              ) (b.filter (k: !(schemaNode ? ${k})) (h.names rawObj))
            )
        )
          (if hasRaw then rawVal else { })
    else
      {
        value = if hasRaw then rawVal else null;
        errors = [ ];
      };

  # Combine base instance raw data with per-parent override using field `combine` reducers (or replace if explicit).
  combineFieldRaw =
    schemaNode: baseVal: ovVal:
    if t.isType schemaNode then
      (
        ty:
        if ty.combine != null then
          (ty.combine [
            {
              from = "base";
              aspect = "base";
              origin = "base";
              value = baseVal;
            }
            {
              from = "override";
              aspect = "override";
              origin = "override";
              value = ovVal;
            }
          ]).value
        else
          ovVal
      )
        (t.toType schemaNode)
    else if h.isPlainAttrs schemaNode && h.isPlainAttrs baseVal && h.isPlainAttrs ovVal then
      baseVal
      // b.mapAttrs (
        k: v:
        if baseVal ? ${k} && schemaNode ? ${k} then combineFieldRaw schemaNode.${k} baseVal.${k} v else v
      ) ovVal
    else
      ovVal;

  evalInstance =
    decl: kKey: instName: rawObj:
    (
      kd:
      (
        from:
        (
          allowed:
          (
            unknownErrs:
            (
              # Lazy fixpoint for `types.derive` reading sibling fields or `self.name`!
              res: {
                data = res.value;
                use = h.toList (rawObj.use or [ ]);
                drop = rawObj.drop or [ ];
                set = h.toList (rawObj.set or [ ]);
                order = rawObj.order or null;
                nestedRaw = h.genAttrs (kd.childKinds or [ ]) (ck: rawObj.${ck} or { });
                errors = unknownErrs ++ res.errors;
              })
              (
                h.fix (
                  selfRes:
                  evalFieldNode decl.subtypes from [ ] (
                    selfRes.value
                    // {
                      name = instName;
                      kind = kd.path;
                    }
                  ) kd.fields (b.intersectAttrs kd.fields rawObj) true
                )
              )
          )
            (
              map (
                k:
                h.errWith from "unknown field `${k}` on kind `${kKey}`" {
                  code = "unknown-field";
                  kind = kKey;
                  path = [ k ];
                  near = h.near k allowed;
                  want = allowed;
                  fix = "declare `yen.kinds.${kKey}.fields.${k}` or check the spelling";
                }
              ) (b.filter (k: !(b.elem k allowed)) (h.names rawObj))
            )
        )
          (h.names kd.fields ++ instMetaKeys ++ (kd.childKinds or [ ]))
      )
        "${kKey}:${instName}"
    )
      decl.kinds.${kKey};

  evalTopInstances =
    decl:
    b.foldl'
      (
        acc: tk:
        (
          node:
          if node == null then
            acc
            // {
              byKind = acc.byKind // {
                ${tk} = { };
              };
            }
          else
            (
              mat:
              (
                rawMap:
                (evaled: {
                  byKind = acc.byKind // {
                    ${tk} = evaled;
                  };
                  errors = acc.errors ++ mat.errors ++ b.concatLists (h.mapAttrsToList (_: x: x.errors) evaled);
                })
                  (
                    b.mapAttrs (
                      n: rawVal:
                      if h.isPlainAttrs rawVal then
                        evalInstance decl tk n rawVal
                      else
                        {
                          data = { };
                          use = [ ];
                          drop = [ ];
                          set = [ ];
                          order = null;
                          nestedRaw = { };
                          errors = [
                            (h.errWith "${tk}:${n}" "instance `yen.${tk}.${n}` must be an attrset" {
                              code = "bad-instance";
                              fix = "write `yen.${tk}.${n} = { ... };`";
                            })
                          ];
                        }
                    ) rawMap
                  )
              )
                (if b.isAttrs mat.value then mat.value else { })
            )
              (d2.matNode [ tk ] node)
        )
          (d2.trieAt [ tk ] decl.trie)
      )
      {
        byKind = { };
        errors = [ ];
      }
      decl.topKindNames;

  # ── Stage 3b: Scope tree expansion (`spawns` + nested kinds + deterministic ordering) ──
  stripSpawnRaw =
    raw:
    if h.isInstRef raw then
      b.removeAttrs raw [
        "__inst"
        "_key"
        "kind"
        "name"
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
      ]
    else if h.isPlainAttrs raw then
      raw
    else
      { };

  # The top-level pass (`topRes.errors`) already reports the errors of each declared instance.
  # A spawned copy keeps only the errors its own override adds, so each error is reported once.
  resolveSpawnedEntry =
    decl: topInsts: childKindKey: childName: rawEntry:
    (
      res: known:
      res
      // {
        errors = b.filter (e: !(b.elem e known)) res.errors;
      }
    )
      (resolveSpawnedRaw decl topInsts childKindKey childName rawEntry)
      (
        topInsts.${childKindKey}.${if h.isInstRef rawEntry then rawEntry.__inst.name else childName}.errors
          or [ ]
      );

  resolveSpawnedRaw =
    decl: topInsts: childKindKey: childName: rawEntry:
    (
      base:
      if h.isInstRef rawEntry && (topInsts.${childKindKey} or { }) ? ${rawEntry.__inst.name} then
        (
          instBase:
          if instBase.errors != [ ] then
            instBase
          else
            (evalInstance decl childKindKey rawEntry.__inst.name (
              instBase.data
              // stripSpawnRaw rawEntry
              // {
                use = instBase.use ++ h.toList (rawEntry.use or [ ]);
                drop = rawEntry.drop or instBase.drop;
                set = instBase.set ++ h.toList (rawEntry.set or [ ]);
                order = rawEntry.order or instBase.order;
              }
            ))
            // {
              inherit (instBase) nestedRaw;
            }
        )
          topInsts.${childKindKey}.${rawEntry.__inst.name}
      else if base != null && h.isPlainAttrs rawEntry then
        evalInstance decl childKindKey childName (
          combineFieldRaw decl.kinds.${childKindKey}.fields base.data (stripSpawnRaw rawEntry)
          // {
            use = base.use ++ h.toList (rawEntry.use or [ ]);
            drop = rawEntry.drop or base.drop;
            set = base.set ++ h.toList (rawEntry.set or [ ]);
            order = rawEntry.order or base.order;
          }
        )
      else
        evalInstance decl childKindKey childName (stripSpawnRaw rawEntry)
    )
      (topInsts.${childKindKey}.${childName} or null);

  mkScopeView =
    scope:
    h.fix (
      selfView:
      (
        parentView:
        scope.data
        // {
          inherit (scope)
            __scope
            __instRef
            depth
            ;
          _key = "scope:${scope.__scope.id}";
          id = scope.__scope.id;
          kind = scope.__scope.kind;
          name = scope.__scope.name;
          parent = parentView;
          up = (if parentView == null then [ ] else parentView.up) ++ [ selfView ];
          rup = [ selfView ] ++ (if parentView == null then [ ] else parentView.rup);
          ref = scope.__instRef;
        }
      )
        (if scope.parent == null then null else mkScopeView scope.parent)
    );

  evalSpawnMatch =
    staticTreeBase: parentScope: spec:
    b.foldl'
      (
        acc: cn:
        (
          sel:
          if sel == null then
            acc
          else if s.hasDownward sel then
            acc
            // {
              errors = acc.errors ++ [
                (h.errWith parentScope.id
                  "selector in `spawns` uses a downward axis (`child`/`has`/`sibling`), violating spawn stratification"
                  {
                    code = "spawn-stratification";
                    instance = cn;
                    fix = "use only data fields and upward axes (`parent`/`under`/`nearest`/`via`) in `spawns` selectors";
                  }
                )
              ];
            }
          else if s.evalStatic staticTreeBase parentScope sel then
            acc
            // {
              matched = acc.matched // {
                ${cn} = spec.instances.${cn};
              };
            }
          else
            acc
        )
          (h.getAt spec.field.__field.path spec.instances.${cn})
      )
      {
        matched = { };
        errors = [ ];
      }
      (h.names spec.instances);

  expandChildren =
    decl: topInsts: staticTreeBase: parentScope:
    (
      kd:
      (
        parentView:
        (
          spawnedFromSpawns:
          (
            spawnedFromNested:
            (
              allKids:
              (sortedKids: {
                inherit (sortedKids) scopes;
                inherit (sortedKids) direct;
                errors = spawnedFromSpawns.errors ++ spawnedFromNested.errors ++ sortedKids.errors;
              })
                (
                  (ordered: {
                    direct = map (x: x.scope) ordered;
                    scopes = b.concatMap (x: [ x.scope ] ++ x.descendants) ordered;
                    errors = b.concatMap (x: x.errors) ordered;
                  })
                    (
                      b.sort (
                        a: c:
                        if (a.order or 0) == (c.order or 0) then
                          a.scope.__scope.id < c.scope.__scope.id
                        else
                          (a.order or 0) < (c.order or 0)
                      ) allKids
                    )
                )
            )
              (spawnedFromSpawns.items ++ spawnedFromNested.items)
          )
            (
              b.foldl'
                (
                  acc: ckName:
                  (
                    ckKey:
                    (
                      rawMap:
                      if !b.isAttrs rawMap then
                        acc
                      else
                        b.foldl' (
                          a2: cn:
                          (built: {
                            items = a2.items ++ [ built ];
                            inherit (a2) errors;
                          })
                            (
                              buildScope decl topInsts staticTreeBase parentScope ckKey cn (
                                evalInstance decl ckKey cn (stripSpawnRaw rawMap.${cn})
                              )
                            )
                        ) acc (h.names rawMap)
                    )
                      (parentScope.nestedRaw.${ckName} or { })
                  )
                    (h.renderKind (kd.path ++ [ ckName ]))
                )
                {
                  items = [ ];
                  errors = [ ];
                }
                (kd.childKinds or [ ])
            )
        )
          (
            b.foldl'
              (
                acc: targetKindName:
                (
                  spawnFn:
                  (
                    targetKindKey:
                    if !(decl.kinds ? ${targetKindKey}) then
                      acc
                      // {
                        errors = acc.errors ++ [
                          (h.errWith parentScope.__scope.id
                            "`spawns.${targetKindName}` refers to unknown kind `${targetKindName}`"
                            {
                              code = "unknown-kind";
                              near = h.near targetKindName (h.names decl.kinds);
                              fix = "declare `yen.kinds.${targetKindName}`";
                            }
                          )
                        ];
                      }
                    else if b.isAttrs spawnFn && spawnFn ? __yenSpawnMatch then
                      (
                        mRes:
                        b.foldl' (
                          a2: cn:
                          (built: {
                            items = a2.items ++ [ built ];
                            inherit (a2) errors;
                          })
                            (
                              buildScope decl topInsts staticTreeBase parentScope targetKindKey cn (
                                resolveSpawnedEntry decl topInsts targetKindKey cn mRes.matched.${cn}
                              )
                            )
                        ) (acc // { errors = acc.errors ++ mRes.errors; }) (h.names mRes.matched)
                      )
                        (evalSpawnMatch staticTreeBase parentScope spawnFn.__yenSpawnMatch)
                    else
                      (
                        resMap:
                        if !b.isAttrs resMap then
                          acc
                          // {
                            errors = acc.errors ++ [
                              (h.errWith parentScope.__scope.id "`spawns.${targetKindName}` must return an attrset" {
                                code = "bad-spawns";
                                got = b.typeOf resMap;
                                fix = "return `{ <name> = <instance>; }` from `spawns.${targetKindName}`";
                              })
                            ];
                          }
                        else
                          b.foldl' (
                            a2: cn:
                            (built: {
                              items = a2.items ++ [ built ];
                              inherit (a2) errors;
                            })
                              (
                                buildScope decl topInsts staticTreeBase parentScope targetKindKey cn (
                                  resolveSpawnedEntry decl topInsts targetKindKey cn resMap.${cn}
                                )
                              )
                          ) acc (h.names resMap)
                      )
                        (if b.isFunction spawnFn then spawnFn parentView else spawnFn)
                  )
                    (
                      if decl.kinds ? ${h.renderKind (kd.path ++ [ targetKindName ])} then
                        h.renderKind (kd.path ++ [ targetKindName ])
                      else
                        targetKindName
                    )
                )
                  kd.spawns.${targetKindName}
              )
              {
                items = [ ];
                errors = [ ];
              }
              (h.names kd.spawns)
          )
      )
        (mkScopeView parentScope)
    )
      decl.kinds.${parentScope.kindKey};

  buildScope =
    decl: topInsts: staticTreeBase: parent: kindKey: name: instRes:
    (
      kd:
      (
        seg:
        (
          path:
          (
            id:
            (
              instRef:
              (built: {
                inherit (built) scope;
                descendants = built.kids.scopes;
                order = if instRes.order == null then 0 else instRes.order;
                errors = instRes.errors ++ built.kids.errors;
              })
                (
                  h.fix (st: {
                    scope = {
                      __scope = {
                        inherit id name path;
                        kind = kd.path;
                      };
                      __instRef = instRef;
                      _key = "scope:${id}";
                      inherit
                        id
                        name
                        kindKey
                        parent
                        ;
                      kind = kd.path;
                      inherit (instRes) data;
                      inherit (instRes)
                        use
                        drop
                        set
                        order
                        nestedRaw
                        ;
                      depth = if parent == null then 0 else parent.depth + 1;
                      up = (if parent == null then [ ] else parent.up) ++ [ st.scope ];
                      rup = [ st.scope ] ++ (if parent == null then [ ] else parent.rup);
                      children = st.kids.direct;
                      descendants = st.kids.scopes;
                    };
                    kids = expandChildren decl topInsts staticTreeBase st.scope;
                  })
                )
            )
              (
                s.attachMethods {
                  __inst = {
                    kind = kd.path;
                    inherit name;
                  };
                  _key = "inst:${kindKey}:${name}";
                  kind = kd.path;
                  inherit name;
                }
              )
          )
            (if parent == null then "root" else h.renderScope path)
        )
          (if parent == null then [ ] else parent.__scope.path ++ [ seg ])
      )
        {
          kind = kd.path;
          inherit name;
        }
    )
      decl.kinds.${kindKey};

  # ── Stage 3c: EDB Fact extraction for unified Tupu Datalog! ──
  isOpaqueType =
    schemaNode:
    schemaNode != null
    && t.isType schemaNode
    &&
      (
        ty:
        b.elem ty.name [
          "any"
          "attrs"
          "rawFunction"
        ]
        || ((ty.outerKind or null) == "maybe" && isOpaqueType ty.elemType)
      )
        (t.toType schemaNode);

  extractValueAtoms =
    nodeId: fPath: schemaNode: val:
    (
      fKey:
      if val == null then
        {
          atoms = [ ];
          opaque = [ ];
        }
      else if isOpaqueType schemaNode then
        {
          atoms = [
            [
              "hasField"
              fKey
              nodeId
            ]
          ];
          opaque = [
            {
              field = fKey;
              node = nodeId;
            }
          ];
        }
      else if h.isInstRef val || h.isScope val then
        {
          atoms = [
            [
              "hasField"
              fKey
              nodeId
            ]
            [
              "ref"
              fKey
              nodeId
              (h.renderKind (if h.isInstRef val then val.__inst.kind else val.__scope.kind))
              (if h.isInstRef val then val.__inst.name else val.__scope.name)
            ]
          ];
          opaque = [ ];
        }
      else if b.isString val || b.isInt val || b.isBool val then
        {
          atoms = [
            [
              "hasField"
              fKey
              nodeId
            ]
            [
              "val"
              fKey
              nodeId
              val
            ]
          ];
          opaque = [ ];
        }
      else if b.isPath val then
        {
          atoms = [
            [
              "hasField"
              fKey
              nodeId
            ]
            [
              "val"
              fKey
              nodeId
              (toString val)
            ]
          ];
          opaque = [ ];
        }
      else if b.isList val then
        (
          elemSchema:
          b.foldl'
            (
              acc: x:
              (sub: {
                atoms = acc.atoms ++ sub.atoms;
                opaque = acc.opaque ++ sub.opaque;
              })
                (extractValueAtoms nodeId fPath elemSchema x)
            )
            {
              atoms = [
                [
                  "hasField"
                  fKey
                  nodeId
                ]
              ]
              ++ h.optional (val != [ ] && !(isOpaqueType elemSchema)) [
                "val"
                fKey
                nodeId
                (t.jsonSafe val)
              ];
              opaque = [ ];
            }
            val
        )
          (if schemaNode != null && t.isType schemaNode then (t.toType schemaNode).elemType else null)
      else if h.isPlainAttrs val then
        if schemaNode != null && !(t.isType schemaNode) && b.isAttrs schemaNode then
          b.foldl'
            (
              acc: k:
              (sub: {
                atoms = acc.atoms ++ sub.atoms;
                opaque = acc.opaque ++ sub.opaque;
              })
                (extractValueAtoms nodeId (fPath ++ [ k ]) (schemaNode.${k} or null) val.${k})
            )
            {
              atoms = [
                [
                  "hasField"
                  fKey
                  nodeId
                ]
              ];
              opaque = [
                {
                  field = fKey;
                  node = nodeId;
                }
              ];
            }
            (h.names val)
        else
          {
            atoms = [
              [
                "hasField"
                fKey
                nodeId
              ]
            ];
            opaque = [
              {
                field = fKey;
                node = nodeId;
              }
            ];
          }
      else
        {
          atoms = [
            [
              "hasField"
              fKey
              nodeId
            ]
          ];
          opaque = [
            {
              field = fKey;
              node = nodeId;
            }
          ];
        }
    )
      (h.renderKind fPath);

  extractNodeDataFacts =
    decl: nodeId: kindKey: name: data:
    (
      kd:
      (
        redacted:
        b.foldl'
          (
            acc: k:
            (sub: {
              atoms = acc.atoms ++ sub.atoms;
              opaque = acc.opaque ++ sub.opaque;
            })
              (extractValueAtoms nodeId [ k ] (kd.fields.${k} or null) redacted.${k})
          )
          {
            atoms = [
              [
                "node"
                nodeId
              ]
              [
                "nodeOf"
                nodeId
                kindKey
                name
              ]
              [
                "val"
                "name"
                nodeId
                name
              ]
              [
                "hasField"
                "name"
                nodeId
              ]
            ]
            ++ map (superK: [
              "kind"
              superK
              nodeId
            ]) (decl.supertypes.${kindKey} or [ kindKey ]);
            opaque = [ ];
          }
          (h.names redacted)
      )
        (t.redactTree kd.fields data)
    )
      decl.kinds.${kindKey};

  nearestFactsForScope =
    decl: scope:
    b.concatMap (
      kKey:
      (
        found:
        h.optional (found != null) [
          "nearest"
          kKey
          scope.id
          found.id
        ]
      )
        (h.first (anc: b.elem anc.kindKey (decl.subtypes.${kKey} or [ kKey ])) scope.rup)
    ) (h.names decl.kinds);

  extractScopeFacts =
    decl: scope:
    (base: {
      atoms = [
        [
          "scope"
          scope.id
        ]
        [
          "instance"
          scope.id
          scope.kindKey
          scope.name
        ]
      ]
      ++ h.optional (scope.parent != null) [
        "parent"
        scope.id
        scope.parent.id
      ]
      ++ map (anc: [
        "ancestor"
        scope.id
        anc.id
      ]) (b.tail scope.rup)
      ++ h.optional (scope.children != [ ]) [
        "hasChild"
        scope.id
      ]
      ++ nearestFactsForScope decl scope
      ++ base.atoms;
      inherit (base) opaque;
    })
      (extractNodeDataFacts decl scope.id scope.kindKey scope.name scope.data);

  # Emit `node`/`nodeOf`/`val`/`ref` facts ONLY for unspawned data-only instances
  # (e.g. `yen.system.aarch64-darwin`, `yen.gpu.nvidia`, passive `yen.user.sso-bot`)
  # so already-spawned scopes never get duplicate shadow nodes in Datalog queries!
  extractDataOnlyFacts =
    decl: byInst: topInsts:
    b.foldl'
      (
        acc: tk:
        b.foldl' (
          a2: n:
          if (byInst.${tk} or { }) ? ${n} then
            a2
          else
            (res: {
              atoms = a2.atoms ++ res.atoms;
              opaque = a2.opaque ++ res.opaque;
            })
              (extractNodeDataFacts decl "inst:${tk}:${n}" tk n topInsts.${tk}.${n}.data)
        ) acc (h.names (topInsts.${tk} or { }))
      )
      {
        atoms = [ ];
        opaque = [ ];
      }
      decl.topKindNames;

  buildTree =
    decl:
    (
      topRes:
      (
        instData:
        (
          staticTreeBase:
          (
            rootInst:
            (
              rootBuilt:
              (
                allScopes:
                (
                  byInstMap:
                  (
                    scopeFactsRes:
                    (dataOnlyRes: {
                      inherit instData;
                      topInstances = topRes.byKind;
                      root = rootBuilt.scope;
                      scopes = allScopes;
                      byId = b.listToAttrs (
                        map (sc: {
                          name = sc.id;
                          value = sc;
                        }) allScopes
                      );
                      scopeData = b.listToAttrs (
                        map (sc: {
                          name = sc.id;
                          value = sc.data;
                        }) allScopes
                      );
                      scopeView = b.listToAttrs (
                        map (sc: {
                          name = sc.id;
                          value = mkScopeView sc;
                        }) allScopes
                      );
                      byInst = byInstMap;
                      inherit (decl) subtypes supertypes;
                      edbFacts = scopeFactsRes.atoms ++ dataOnlyRes.atoms;
                      opaqueFields = scopeFactsRes.opaque ++ dataOnlyRes.opaque;
                      treeErrors = topRes.errors ++ rootBuilt.errors;
                    })
                      (extractDataOnlyFacts decl byInstMap topRes.byKind)
                  )
                    (
                      b.foldl'
                        (
                          acc: sc:
                          (res: {
                            atoms = acc.atoms ++ res.atoms;
                            opaque = acc.opaque ++ res.opaque;
                          })
                            (extractScopeFacts decl sc)
                        )
                        {
                          atoms = [ ];
                          opaque = [ ];
                        }
                        allScopes
                    )
                )
                  (b.mapAttrs (_: xs: b.groupBy (sc: sc.name) xs) (b.groupBy (sc: sc.kindKey) allScopes))
              )
                ([ rootBuilt.scope ] ++ rootBuilt.descendants)
            )
              (buildScope decl topRes.byKind staticTreeBase null "root" "root" rootInst)
          )
            (
              if (topRes.byKind.root or { }) != { } then
                topRes.byKind.root.${b.head (h.names topRes.byKind.root)}
              else
                evalInstance decl "root" "root" { }
            )
        )
          {
            inherit instData;
            inherit (decl) subtypes supertypes;
          }
      )
        (b.mapAttrs (_: m: b.mapAttrs (_: x: x.data) m) topRes.byKind)
    )
      (evalTopInstances decl);
in
{
  inherit
    buildTree
    mkScopeView
    extractScopeFacts
    ;
}
