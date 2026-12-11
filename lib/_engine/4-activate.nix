# Stage 4: Unified Tupu-inspired Datalog activation solver (`at` + `at.rule` + `use` + `drop` + `on`
# + `yen.relations` + kit `roleMatch`), automatic `_member` scope spawning, role cardinality checks,
# ranked `settings` resolution (`reduce.layers`), and proof-backed `explain`.
self:
let
  b = builtins;
  h = self._core.helpers;
  t = self._core.types;
  r = self._core.reduce;
  s = self._core.select;
  d = self._core.datalog;
  dr = self._core.datalog_ref;
  sc = self._core.select_compile;
  d2 = self._engine."2-declare";
  t3 = self._engine."3-tree";

  v = name: { var = name; };

  # ── Compile user `yen.relations` rules through the one by-reference rule compiler ──
  compileAllRelations =
    relations:
    (compiled: {
      rules = map (x: x.rule) (b.filter (x: x.errors == [ ]) compiled);
      errors = b.concatMap (x: x.errors) compiled;
    })
      (
        b.concatLists (
          h.mapAttrsToList (
            relName: rDecl:
            map (dr.ruleWith null (body: body.head or null) "relation:${relName}") (h.toList rDecl)
          ) relations
        )
      );

  # ── Compile aspect `at`, `use`, `drop`, and assembly `role.at` into ONE unified Datalog program! ──
  unwrapUseRef = u: if b.isAttrs u && u ? __yenBind then u.__yenBind else u;

  aspectKeyOf =
    ref:
    if h.isAspectRef ref then
      "aspect:${h.renderKind ref.__aspect.path}"
    else if h.isKitRoleRef ref then
      "krole:${ref.__kitRole.kit}:${ref.__kitRole.role}"
    else if h.isAssemblyRoleRef ref then
      "arole:${ref.__assemblyRole.assembly}:${ref.__assemblyRole.role}"
    else
      null;

  targetReqPred = droppedTargets: tk: if droppedTargets ? ${tk} then "req:${tk}" else "has:${tk}";

  compileAspectRules =
    decl: droppedTargets:
    b.foldl'
      (
        acc: aKey:
        (
          asp:
          (
            fullKey:
            (
              atComp:
              (
                useRules:
                (
                  dropSelfRules:
                  (
                    dropSubRules:
                    (hasRules: {
                      rules = acc.rules ++ atComp.rules ++ useRules ++ dropSelfRules ++ dropSubRules ++ hasRules;
                      exts = acc.exts // atComp.exts;
                    })
                      (
                        if droppedTargets ? ${fullKey} then
                          [
                            {
                              head = [
                                "drop:${fullKey}"
                                (v "S")
                              ];
                              pos = [
                                [
                                  "ancestor"
                                  (v "S")
                                  (v "Anc")
                                ]
                                [
                                  "dropSub:${fullKey}"
                                  (v "Anc")
                                ]
                              ];
                              neg = [ ];
                            }
                            {
                              head = [
                                "has:${fullKey}"
                                (v "S")
                              ];
                              pos = [
                                [
                                  "req:${fullKey}"
                                  (v "S")
                                ]
                              ];
                              neg = [
                                [
                                  "drop:${fullKey}"
                                  (v "S")
                                ]
                              ];
                            }
                          ]
                        else
                          [ ]
                      )
                  )
                    (
                      b.concatMap (
                        dr:
                        (
                          dk:
                          h.optional (dk != null) {
                            head = [
                              "dropSub:${dk}"
                              (v "S")
                            ];
                            pos = [
                              [
                                "has:${fullKey}"
                                (v "S")
                              ]
                            ];
                            neg = [ ];
                          }
                        )
                          (aspectKeyOf dr)
                      ) asp.dropSubtree
                    )
                )
                  (
                    b.concatMap (
                      dr:
                      (
                        dk:
                        h.optional (dk != null) {
                          head = [
                            "drop:${dk}"
                            (v "S")
                          ];
                          pos = [
                            [
                              "has:${fullKey}"
                              (v "S")
                            ]
                          ];
                          neg = [ ];
                        }
                      )
                        (aspectKeyOf dr)
                    ) asp.dropSelf
                  )
              )
                (
                  b.concatMap (
                    u:
                    (
                      uk:
                      h.optional (uk != null) {
                        head = [
                          (targetReqPred droppedTargets uk)
                          (v "S")
                        ];
                        pos = [
                          [
                            "has:${fullKey}"
                            (v "S")
                          ]
                        ];
                        neg = [ ];
                      }
                    )
                      (aspectKeyOf (unwrapUseRef u))
                  ) asp.use
                )
            )
              (
                if asp.hasExplicitAt then
                  sc.compile "at_${aKey}" [ (targetReqPred droppedTargets fullKey) ] asp.at
                else
                  {
                    rules = [ ];
                    exts = { };
                  }
              )
          )
            "aspect:${aKey}"
        )
          decl.aspects.${aKey}
      )
      {
        rules = [ ];
        exts = { };
      }
      (h.names decl.aspects);

  dropTargetHasRules = tk: [
    {
      head = [
        "drop:${tk}"
        (v "S")
      ];
      pos = [
        [
          "ancestor"
          (v "S")
          (v "Anc")
        ]
        [
          "dropSub:${tk}"
          (v "Anc")
        ]
      ];
      neg = [ ];
    }
    {
      head = [
        "has:${tk}"
        (v "S")
      ];
      pos = [
        [
          "req:${tk}"
          (v "S")
        ]
      ];
      neg = [
        [
          "drop:${tk}"
          (v "S")
        ]
      ];
    }
  ];

  compileAssemblyRoleRules =
    decl: droppedTargets:
    (
      roleComp:
      (
        roleKeys:
        roleComp
        // {
          rules =
            roleComp.rules
            ++ b.concatMap (tk: if droppedTargets ? ${tk} then dropTargetHasRules tk else [ ]) roleKeys;
        }
      )
        (
          h.uniq (
            b.concatLists (
              h.mapAttrsToList (
                asmName: asm:
                b.concatMap (rn: [
                  "arole:${asmName}:${rn}"
                  "krole:${asm.kit}:${rn}"
                ]) (h.names asm.roles)
              ) decl.assemblies
            )
          )
        )
    )
      (
        b.foldl'
          (
            acc: asmName:
            (
              asm:
              b.foldl' (
                a2: roleName:
                (
                  roleObj:
                  (
                    rmPred: aroleKey: kroleKey:
                    (
                      comp:
                      (
                        dNorm:
                        (
                          useRules:
                          (
                            dropSelfRules:
                            (dropSubRules: {
                              rules =
                                a2.rules
                                ++ comp.rules
                                ++ [
                                  {
                                    head = [
                                      (targetReqPred droppedTargets aroleKey)
                                      (v "S")
                                    ];
                                    pos = [
                                      [
                                        rmPred
                                        (v "S")
                                      ]
                                    ];
                                    neg =
                                      if droppedTargets ? ${kroleKey} then
                                        [
                                          [
                                            "drop:${kroleKey}"
                                            (v "S")
                                          ]
                                        ]
                                      else
                                        [ ];
                                  }
                                  {
                                    head = [
                                      (targetReqPred droppedTargets kroleKey)
                                      (v "S")
                                    ];
                                    pos = [
                                      [
                                        rmPred
                                        (v "S")
                                      ]
                                    ];
                                    neg =
                                      if droppedTargets ? ${aroleKey} then
                                        [
                                          [
                                            "drop:${aroleKey}"
                                            (v "S")
                                          ]
                                        ]
                                      else
                                        [ ];
                                  }
                                ]
                                ++ useRules
                                ++ dropSelfRules
                                ++ dropSubRules;
                              exts = a2.exts // comp.exts;
                            })
                              (
                                b.concatMap (
                                  dr:
                                  (
                                    dk:
                                    h.optional (dk != null) {
                                      head = [
                                        "dropSub:${dk}"
                                        (v "S")
                                      ];
                                      pos = [
                                        [
                                          "has:${aroleKey}"
                                          (v "S")
                                        ]
                                      ];
                                      neg = [ ];
                                    }
                                  )
                                    (aspectKeyOf dr)
                                ) dNorm.subtree
                              )
                          )
                            (
                              b.concatMap (
                                dr:
                                (
                                  dk:
                                  h.optional (dk != null) {
                                    head = [
                                      "drop:${dk}"
                                      (v "S")
                                    ];
                                    pos = [
                                      [
                                        "has:${aroleKey}"
                                        (v "S")
                                      ]
                                    ];
                                    neg = [ ];
                                  }
                                )
                                  (aspectKeyOf dr)
                              ) dNorm.self
                            )
                        )
                          (
                            b.concatMap (
                              u:
                              (
                                uk:
                                h.optional (uk != null) {
                                  head = [
                                    (targetReqPred droppedTargets uk)
                                    (v "S")
                                  ];
                                  pos = [
                                    [
                                      "has:${aroleKey}"
                                      (v "S")
                                    ]
                                  ];
                                  neg = [ ];
                                }
                              )
                                (aspectKeyOf (unwrapUseRef u))
                            ) (roleObj.use or [ ])
                          )
                      )
                        (normScopeDrop (roleObj.drop or [ ]))
                    )
                      (sc.compile "role_${asmName}_${roleName}" [ rmPred ] roleObj.at)
                  )
                    "roleMatch:${asmName}:${roleName}"
                    "arole:${asmName}:${roleName}"
                    "krole:${asm.kit}:${roleName}"
                )
                  asm.roles.${roleName}
              ) acc (h.names asm.roles)
            )
              decl.assemblies.${asmName}
          )
          {
            rules = [ ];
            exts = { };
          }
          (h.names decl.assemblies)
      );

  # Scope-level `use` and `drop` EDB facts from declared instances
  normScopeDrop =
    dr:
    if b.isAttrs dr && (dr ? self || dr ? subtree) then
      {
        self = h.toList (dr.self or [ ]);
        subtree = h.toList (dr.subtree or [ ]);
      }
    else
      {
        self = h.toList dr;
        subtree = [ ];
      };

  droppedTargetSet =
    decl: scopes:
    h.keySet (
      b.filter (x: x != null) (
        b.concatLists (
          h.mapAttrsToList (_: asp: map aspectKeyOf (asp.dropSelf ++ asp.dropSubtree)) decl.aspects
        )
        ++ b.concatLists (
          h.mapAttrsToList (
            _: asm:
            b.concatLists (
              h.mapAttrsToList (
                _: roleObj:
                (dNorm: map aspectKeyOf (dNorm.self ++ dNorm.subtree)) (normScopeDrop (roleObj.drop or [ ]))
              ) asm.roles
            )
          ) decl.assemblies
        )
        ++ b.concatMap (
          scObj: (dNorm: map aspectKeyOf (dNorm.self ++ dNorm.subtree)) (normScopeDrop scObj.drop)
        ) scopes
      )
    );

  scopeControlFacts =
    droppedTargets: scopes:
    b.concatMap (
      scObj:
      (
        dNorm:
        b.concatMap (
          u:
          (
            uk:
            h.optional (uk != null) [
              (targetReqPred droppedTargets uk)
              scObj.id
            ]
          )
            (aspectKeyOf (unwrapUseRef u))
        ) scObj.use
        ++ b.concatMap (
          dr:
          (
            dk:
            h.optional (dk != null) [
              "drop:${dk}"
              scObj.id
            ]
          )
            (aspectKeyOf dr)
        ) dNorm.self
        ++ b.concatMap (
          dr:
          (
            dk:
            h.optional (dk != null) [
              "dropSub:${dk}"
              scObj.id
            ]
          )
            (aspectKeyOf dr)
        ) dNorm.subtree
      )
        (normScopeDrop scObj.drop)
    ) scopes;

  # Bridge rules `[ "has" fullKey S ] :- [ "has:${fullKey}" S ]` ONLY if user `yen.relations` reads 2-ary `has`!
  relReadsHas =
    relRules: b.any (r: b.any (a: b.head a == "has") ((r.pos or [ ]) ++ (r.neg or [ ]))) relRules;

  allHasTargets =
    decl:
    map (aKey: "aspect:${aKey}") (h.names decl.aspects)
    ++ b.concatLists (
      h.mapAttrsToList (
        asmName: asm:
        b.concatMap (rn: [
          "arole:${asmName}:${rn}"
          "krole:${asm.kit}:${rn}"
        ]) (h.names asm.roles)
      ) decl.assemblies
    );

  bridgeHasRules =
    decl:
    map (tk: {
      head = [
        "has"
        tk
        (v "S")
      ];
      pos = [
        [
          "has:${tk}"
          (v "S")
        ]
      ];
      neg = [ ];
    }) (h.uniq (allHasTargets decl));

  collectHasFacts =
    decl: solvedDb:
    b.concatMap (
      tk:
      b.concatMap (
        row:
        (sid: [
          [
            "has"
            tk
            sid
          ]
          [
            "has:${tk}"
            sid
          ]
        ])
          (b.elemAt row 1)
      ) (solvedDb."has:${tk}".rows or [ ])
    ) (h.uniq (allHasTargets decl));

  # ── Build direct role bindings on matched scopes `S` (zero synthetic `_member` scopes) & check cardinality ──
  buildMemberBindings =
    decl: tree: solvedDb:
    b.foldl'
      (
        acc: asmName:
        (
          asm:
          b.foldl' (
            a2: roleName:
            (
              roleObj:
              (
                matchedIds:
                (
                  cnt:
                  (minErr: maxErr: newBindings: {
                    bindings = a2.bindings ++ newBindings;
                    errors = a2.errors ++ minErr ++ maxErr;
                  })
                    (h.optional (cnt < roleObj.min) (
                      h.errWith "assembly:${asmName}.${roleName}"
                        "role `${roleName}` in assembly `${asmName}` requires at least ${toString roleObj.min} scope(s), got ${toString cnt}"
                        {
                          code = "role-cardinality";
                          assembly = asmName;
                          role = roleName;
                          inherit (roleObj) min;
                          got = cnt;
                          fix = "widen `roles.${roleName}.at` so enough scopes match";
                        }
                    ))
                    (h.optional (roleObj.max != null && cnt > roleObj.max) (
                      h.errWith "assembly:${asmName}.${roleName}"
                        "role `${roleName}` in assembly `${asmName}` allows at most ${toString roleObj.max} scope(s), got ${toString cnt}"
                        {
                          code = "role-cardinality";
                          assembly = asmName;
                          role = roleName;
                          inherit (roleObj) max;
                          got = cnt;
                          fix = "narrow `roles.${roleName}.at` to at most ${toString roleObj.max} scope(s)";
                        }
                    ))
                    (
                      map (sid: {
                        scope = tree.byId.${sid};
                        assemblyName = asm.name;
                        kitName = asm.kit;
                        roleName = roleObj.name;
                        assemblyRef = asm.ref;
                        roleRef = roleObj.kitRoleRef;
                        asmRoleRef = roleObj.ref;
                        roleSettings = roleObj.settings;
                        slots = asm.slots or { };
                        roleUse = roleObj.use or [ ];
                        roleSet = roleObj.set or [ ];
                        roleDecl = roleObj.decl;
                        inherit (roleObj) exportsSchema;
                      }) matchedIds
                    )
                )
                  (b.length matchedIds)
              )
                (
                  b.sort (x: y: x < y) (
                    map (row: b.elemAt row 1) (solvedDb."has:arole:${asmName}:${roleName}".rows or [ ])
                  )
                )
            )
              asm.roles.${roleName}
          ) acc (h.names asm.roles)
        )
          decl.assemblies.${asmName}
      )
      {
        bindings = [ ];
        errors = [ ];
      }
      (h.names decl.assemblies);

  # ── Ranked `settings` resolution per active `(aspectKey, scopeId)` via `reduce.layers` / `ty.combine` ──
  # Ranks: 0 (schema defaults) < 10 (root `set`) < 10 + depth (ancestor `set`)
  #      < 100 (aspect `set`) < 150 (scope `set`) < 200 (active aspect `use` bind) < 300 (scope `use` bind)
  bindEntriesFor =
    targetKey: origin: rank: list:
    b.concatMap (
      item:
      if b.isAttrs item && item ? __yenBind && aspectKeyOf item.__yenBind == targetKey then
        [
          {
            from = origin;
            aspect = targetKey;
            inherit origin;
            value = {
              inherit rank;
              set = item.settings;
            };
          }
        ]
      else
        [ ]
    ) list;

  checkSettingsNode =
    decl: aKey: scope: path: schemaNode: valNode:
    b.foldl'
      (
        acc: sk:
        (
          entry:
          if !(t.isType entry) && h.isPlainAttrs entry then
            (sub: {
              value = acc.value // {
                ${sk} = sub.value;
              };
              errors = acc.errors ++ sub.errors;
            })
              (
                checkSettingsNode decl aKey scope (path ++ [ sk ]) entry (
                  if h.isPlainAttrs (valNode.${sk} or null) then valNode.${sk} else { }
                )
              )
          else
            (
              ty:
              if valNode ? ${sk} then
                {
                  value = acc.value // {
                    ${sk} = t.applyDefaults ty valNode.${sk};
                  };
                  errors =
                    acc.errors
                    ++ t.checkWith decl.subtypes "aspect:${aKey}@${scope.id}" (path ++ [ sk ]) ty valNode.${sk};
                }
              else if ty.hasDefault then
                {
                  value = acc.value // {
                    ${sk} = t.applyDefaults ty ty.default;
                  };
                  inherit (acc) errors;
                }
              else
                {
                  value = acc.value // {
                    ${sk} = null;
                  };
                  errors = acc.errors ++ [
                    (h.errWith "aspect:${aKey}@${scope.id}"
                      "missing required setting `${
                        h.renderKind (b.tail (path ++ [ sk ]))
                      }` for aspect `${aKey}` at `${scope.id}`"
                      {
                        code = "missing-setting";
                        aspect = aKey;
                        scope = scope.id;
                        path = path ++ [ sk ];
                        fix = "supply `${h.renderKind (b.tail (path ++ [ sk ]))}` via `set` or `${aKey} { ... }`";
                      }
                    )
                  ];
                }
            )
              (t.toType entry)
        )
          schemaNode.${sk}
      )
      {
        value = { };
        errors = [ ];
      }
      (h.names schemaNode);

  resolveSettingsNode =
    decl: aKey: scope: path: schemaNode: explicitLayers:
    b.foldl'
      (
        acc: sk:
        (
          entry:
          if !(t.isType entry) && h.isPlainAttrs entry then
            (
              subLayers:
              (sub: {
                value = acc.value // {
                  ${sk} = sub.value;
                };
                errors = acc.errors ++ sub.errors;
              })
                (resolveSettingsNode decl aKey scope (path ++ [ sk ]) entry subLayers)
            )
              (
                b.concatMap (
                  l:
                  if h.isPlainAttrs l.value.set && l.value.set ? ${sk} && h.isPlainAttrs l.value.set.${sk} then
                    [
                      (
                        l
                        // {
                          value = l.value // {
                            set = l.value.set.${sk};
                          };
                        }
                      )
                    ]
                  else
                    [ ]
                ) explicitLayers
              )
          else
            (
              ty:
              (
                matching:
                if ty.combine != null then
                  if matching == [ ] then
                    checkSettingsNode decl aKey scope path { ${sk} = entry; } { }
                  else
                    (
                      red:
                      (finalVal: {
                        value = acc.value // {
                          ${sk} = finalVal;
                        };
                        errors =
                          acc.errors
                          ++ map (
                            e:
                            e
                            // {
                              aspect = aKey;
                              scope = scope.id;
                            }
                          ) red.errors
                          ++ t.checkWith decl.subtypes "aspect:${aKey}@${scope.id}" (path ++ [ sk ]) ty red.value;
                      })
                        (t.applyDefaults ty red.value)
                    )
                      (
                        ty.combine (
                          map (l: {
                            inherit (l) from aspect origin;
                            value = l.value.set.${sk};
                          }) matching
                        )
                      )
                else
                  (
                    fieldLayers:
                    (
                      merged:
                      (checked: {
                        value = acc.value // {
                          ${sk} = checked.value.${sk};
                        };
                        errors =
                          acc.errors
                          ++ map (
                            e:
                            e
                            // {
                              code = if e.code == "layer-conflict" then "settings-conflict" else e.code;
                              aspect = aKey;
                              scope = scope.id;
                            }
                          ) merged.errors
                          ++ checked.errors;
                      })
                        (checkSettingsNode decl aKey scope path { ${sk} = entry; } merged.value)
                    )
                      (r.layers fieldLayers)
                  )
                    (
                      h.optional ty.hasDefault {
                        from = "default";
                        aspect = aKey;
                        origin = "default";
                        value = {
                          rank = 0;
                          set = {
                            ${sk} = ty.default;
                          };
                        };
                      }
                      ++ map (
                        l:
                        l
                        // {
                          value = l.value // {
                            set = {
                              ${sk} = l.value.set.${sk};
                            };
                          };
                        }
                      ) matching
                    )
              )
                (b.filter (l: h.isPlainAttrs l.value.set && l.value.set ? ${sk}) explicitLayers)
            )
              (t.toType entry)
        )
          schemaNode.${sk}
      )
      {
        value = { };
        errors = [ ];
      }
      (h.names schemaNode);

  resolveSettingsFor =
    decl: activeByScope: activeRolesByScope: scope: aKey: asp:
    if asp.settingsSchema == { } then
      {
        value = { };
        errors = [ ];
      }
    else
      (
        targetKey:
        (
          ancSetLayers: aspSetLayers: selfSetLayers: aspUseLayers: roleUseLayers: roleSetLayers: selfUseLayers:
          resolveSettingsNode decl aKey scope [ "settings" ] asp.settingsSchema (
            ancSetLayers
            ++ aspSetLayers
            ++ selfSetLayers
            ++ aspUseLayers
            ++ roleUseLayers
            ++ roleSetLayers
            ++ selfUseLayers
          )
        )
          (b.concatMap (
            anc:
            bindEntriesFor targetKey "set@${anc.id}" (10 + anc.depth) anc.set
            ++ b.concatMap (
              otherKey:
              bindEntriesFor targetKey "set:${otherKey}@${anc.id}" (10 + anc.depth) (
                decl.aspects.${otherKey}.set or [ ]
              )
            ) (activeByScope.${anc.id} or [ ])
            ++ b.concatMap (
              bnd:
              bindEntriesFor targetKey "roleSet:${bnd.assemblyName}.${bnd.roleName}@${anc.id}" (
                10 + anc.depth
              ) bnd.roleSet
            ) (activeRolesByScope.${anc.id} or [ ])
          ) (h.reverse (b.tail scope.rup)))
          (b.concatMap (
            otherKey:
            bindEntriesFor targetKey "set:${otherKey}@${scope.id}" 100 (decl.aspects.${otherKey}.set or [ ])
          ) (activeByScope.${scope.id} or [ ]))
          (bindEntriesFor targetKey "set@${scope.id}" 150 scope.set)
          (b.concatMap (
            otherKey:
            bindEntriesFor targetKey "use:${otherKey}@${scope.id}" 200 (decl.aspects.${otherKey}.use or [ ])
          ) (activeByScope.${scope.id} or [ ]))
          (b.concatMap (
            bnd:
            bindEntriesFor targetKey "roleUse:${bnd.assemblyName}.${bnd.roleName}@${scope.id}" 225 bnd.roleUse
          ) (activeRolesByScope.${scope.id} or [ ]))
          (b.concatMap (
            bnd:
            bindEntriesFor targetKey "roleSet:${bnd.assemblyName}.${bnd.roleName}@${scope.id}" 250 bnd.roleSet
          ) (activeRolesByScope.${scope.id} or [ ]))
          (bindEntriesFor targetKey "use@${scope.id}" 300 scope.use)
      )
        "aspect:${aKey}";

  compileForwardAtRules =
    kKey: sn: sDecl: dir:
    (
      fwdMap:
      b.foldl'
        (
          acc: targetSink:
          (
            spec:
            if h.isForwardSpec spec && spec ? at && s.isSelector spec.at then
              (comp: {
                rules = acc.rules ++ comp.rules;
                exts = acc.exts // comp.exts;
              })
                (
                  sc.compile "sink${dir}_${kKey}_${sn}_${targetSink}" [
                    "sinkIntoAt:${kKey}:${sn}:${dir}:${targetSink}"
                  ] spec.at
                )
            else
              acc
          )
            fwdMap.${targetSink}
        )
        {
          rules = [ ];
          exts = { };
        }
        (h.names fwdMap)
    )
      (if b.isAttrs (sDecl.${dir} or null) then sDecl.${dir} else { });

  compileSinkAtRules =
    decl:
    b.foldl'
      (
        acc: kKey:
        (
          kd:
          b.foldl' (
            a2: sn:
            (
              sDecl:
              (atComp: intoComp: intoParComp: {
                rules = a2.rules ++ atComp.rules ++ intoComp.rules ++ intoParComp.rules;
                exts = a2.exts // atComp.exts // intoComp.exts // intoParComp.exts;
              })
                (
                  if sDecl ? at then
                    sc.compile "sinkat_${kKey}_${sn}" [ "sinkAt:${kKey}:${sn}" ] sDecl.at
                  else
                    {
                      rules = [ ];
                      exts = { };
                    }
                )
                (compileForwardAtRules kKey sn sDecl "into")
                (compileForwardAtRules kKey sn sDecl "intoParent")
            )
              kd.sinks.${sn}
          ) acc (h.names (kd.sinks or { }))
        )
          decl.kinds.${kKey}
      )
      {
        rules = [ ];
        exts = { };
      }
      (h.names decl.kinds);

  # ── Main Stage 4 activation entrypoint ──
  activate =
    decl: tree:
    (
      droppedTargets:
      (
        aspCompiled: asmCompiled: sinkCompiled: relCompiled:
        (
          allRules: allExts: allFacts:
          (
            solved:
            (
              hasFacts:
              (
                activeMap: activeByScope:
                (
                  bindingsRes:
                  (
                    activeRolesByScope:
                    (
                      settingsRes:
                      (undefList: {
                        inherit
                          solved
                          hasFacts
                          ;
                        allScopes = tree.scopes;
                        members = [ ];
                        memberFacts = [ ];
                        memberBindings = bindingsRes.bindings;
                        inherit (tree) byId;
                        active = activeMap;
                        inherit activeByScope;
                        settings = b.mapAttrs (_: b.mapAttrs (_: x: x.value)) settingsRes;
                        undefined = undefList;
                        activateErrors =
                          solved.errors
                          ++ relCompiled.errors
                          ++ bindingsRes.errors
                          ++ b.concatLists (
                            h.mapAttrsToList (
                              _: perScope: b.concatLists (h.mapAttrsToList (_: x: x.errors) perScope)
                            ) settingsRes
                          );
                        explain =
                          aspRef: scopeRef:
                          (targetAtom: {
                            active = solved.model.holds targetAtom;
                            undefined = solved.model.isUndefined targetAtom;
                            proof = d.proof solved.rules solved.model solved.certificate targetAtom;
                            whyNot = d.whyNot solved.rules solved.model targetAtom;
                          })
                            [
                              "has:${
                                if h.isAspectRef aspRef || h.isKitRoleRef aspRef || h.isAssemblyRoleRef aspRef then
                                  d2.hasTargetKey aspRef
                                else if b.isString aspRef && decl.aspects ? ${aspRef} then
                                  "aspect:${aspRef}"
                                else
                                  d2.hasTargetKey aspRef
                              }"
                              (if h.isScope scopeRef then scopeRef.__scope.id else toString scopeRef)
                            ];
                      })
                        (
                          map (a: {
                            aspect = b.substring 4 (b.stringLength (b.head a) - 4) (b.head a);
                            scope = b.elemAt a 1;
                          }) (b.filter (a: h.hasPrefix "has:" (b.head a)) solved.model.undefined)
                        )
                    )
                      (
                        b.mapAttrs (
                          aKey: asp:
                          b.listToAttrs (
                            map (sid: {
                              name = sid;
                              value = resolveSettingsFor decl activeByScope activeRolesByScope tree.byId.${sid} aKey asp;
                            }) (b.filter (sid: activeMap.${aKey}.${sid} or false) (map (x: x.id) tree.scopes))
                          )
                        ) decl.aspects
                      )
                  )
                    (b.groupBy (x: x.scope.id) bindingsRes.bindings)
                )
                  (buildMemberBindings decl tree solved.db)
              )
                (h.genAttrs (h.names decl.aspects) (
                  aKey:
                  h.genAttrs (map (x: x.id) tree.scopes) (
                    sid:
                    solved.model.holds [
                      "has:aspect:${aKey}"
                      sid
                    ]
                  )
                ))
                (
                  h.genAttrs (map (x: x.id) tree.scopes) (
                    sid:
                    b.filter (
                      aKey:
                      solved.model.holds [
                        "has:aspect:${aKey}"
                        sid
                      ]
                    ) (h.names decl.aspects)
                  )
                )
            )
              (collectHasFacts decl solved.db)
          )
            (d.solveProgramWith { ext = allExts; } allRules allFacts)
        )
          (
            aspCompiled.rules
            ++ asmCompiled.rules
            ++ sinkCompiled.rules
            ++ relCompiled.rules
            ++ (
              if relReadsHas (relCompiled.rules ++ sinkCompiled.rules ++ aspCompiled.rules) then
                bridgeHasRules decl
              else
                [ ]
            )
          )
          (b.mapAttrs (
            _: fn: ts:
            fn (tree.scopeView.${b.elemAt ts 0} or (b.elemAt ts 0)) == true
          ) (aspCompiled.exts // asmCompiled.exts // sinkCompiled.exts))
          (tree.edbFacts ++ scopeControlFacts droppedTargets tree.scopes)
      )
        (compileAspectRules decl droppedTargets)
        (compileAssemblyRoleRules decl droppedTargets)
        (compileSinkAtRules decl)
        (compileAllRelations decl.relations)
    )
      (droppedTargetSet decl tree.scopes);
in
{
  inherit activate;
}
