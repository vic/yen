# Stage 4: Unified Tupu-inspired Datalog activation solver (`at` + `at.rule` + `use` + `drop` + `on`
# + `yen.relations` + kit `roleMatch`), automatic `_member` scope spawning, role cardinality checks,
# ranked `settings` resolution (`reduce.layers`), and proof-backed `explain`.
self:
let
  b = builtins;
  h = self._core.helpers;
  t = self._core.types;
  r = self._core.reduce;
  d = self._core.datalog;
  sc = self._core.select_compile;
  d2 = self._engine."2-declare";
  t3 = self._engine."3-tree";

  v = name: { var = name; };

  # ── Compile user `yen.relations` rules (zero strings, curried relation refs + ref-field joins!) ──
  ownVar =
    i: term:
    if b.isAttrs term && term ? var && h.hasPrefix "#" term.var then
      { var = "${term.var}${toString i}"; }
    else
      term;

  expandLit =
    i: l:
    if b.isAttrs l && l ? atom then
      {
        atom = map (ownVar i) l.atom;
        join = map (map (ownVar i)) (l.join or [ ]);
      }
    else
      {
        atom = l;
        join = [ ];
      };

  compileUserRule =
    relName: ruleFn:
    (
      body:
      (headLit: posLits: negLits: {
        head = d.atom headLit.atom;
        pos =
          map (x: x.atom) posLits
          ++ map d.atom (body.when or [ ])
          ++ headLit.join
          ++ b.concatMap (x: x.join) (posLits ++ negLits);
        neg = map (x: x.atom) negLits;
        aggs = body.aggs or [ ];
      })
        (expandLit 9000 body.head)
        (b.genList (i: expandLit i (b.elemAt (body.pos or [ ]) i)) (b.length (body.pos or [ ])))
        (b.genList (i: expandLit (i + 1000) (b.elemAt (body.neg or [ ]) i)) (b.length (body.neg or [ ])))
    )
      (ruleFn (b.mapAttrs (x: _: d.mkVar x) (b.functionArgs ruleFn)));

  compileAllRelations =
    relations:
    b.concatLists (
      h.mapAttrsToList (
        relName: rDecl: map (compileUserRule relName) (b.filter b.isFunction (h.toList rDecl))
      ) relations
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

  compileAssemblyRoleRules =
    decl:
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
                rmPred:
                (comp: {
                  rules =
                    a2.rules
                    ++ comp.rules
                    ++ [
                      {
                        head = [
                          "has:arole:${asmName}:${roleName}"
                          (v "S")
                        ];
                        pos = [
                          [
                            rmPred
                            (v "S")
                          ]
                        ];
                        neg = [ ];
                      }
                      {
                        head = [
                          "has:krole:${asm.kit}:${roleName}"
                          (v "S")
                        ];
                        pos = [
                          [
                            rmPred
                            (v "S")
                          ]
                        ];
                        neg = [ ];
                      }
                    ];
                  exts = a2.exts // comp.exts;
                })
                  (sc.compile "role_${asmName}_${roleName}" [ rmPred ] roleObj.at)
              )
                "roleMatch:${asmName}:${roleName}"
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
      (h.names decl.assemblies);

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

  # ── Spawn assembly `_member` scopes from `roleMatch(asm, role, S)` & check cardinality ──
  mkMemberScope =
    hostScope: asm: roleObj:
    (
      id:
      h.fix (ms: {
        __scope = {
          inherit id;
          kind = [ "_member" ];
          name = "${asm.name}.${roleObj.name}";
          path = hostScope.__scope.path ++ [
            {
              kind = [ "_member" ];
              name = "${asm.name}.${roleObj.name}";
            }
          ];
        };
        __instRef = roleObj.ref;
        _key = "scope:${id}";
        inherit id;
        kindKey = "_member";
        kind = [ "_member" ];
        name = "${asm.name}.${roleObj.name}";
        parent = hostScope;
        data = { };
        use = h.toList (roleObj.decl.use or [ ]);
        drop = roleObj.decl.drop or [ ];
        set = h.toList (roleObj.decl.set or [ ]);
        order = roleObj.decl.order or 0;
        nestedRaw = { };
        depth = hostScope.depth + 1;
        up = hostScope.up ++ [ ms ];
        rup = [ ms ] ++ hostScope.rup;
        children = [ ];
        descendants = [ ];
        isMember = true;
        assemblyName = asm.name;
        kitName = asm.kit;
        roleName = roleObj.name;
        assemblyRef = asm.ref;
        roleRef = roleObj.kitRoleRef;
        asmRoleRef = roleObj.ref;
        roleSettings = roleObj.settings;
        roleDecl = roleObj.decl;
        inherit (roleObj) exportsSchema;
      })
    )
      "${hostScope.id}/_member:${asm.name}.${roleObj.name}";

  spawnMembers =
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
                  (minErr: maxErr: newMembers: {
                    members = a2.members ++ newMembers;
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
                    (map (sid: mkMemberScope tree.byId.${sid} asm roleObj) matchedIds)
                )
                  (b.length matchedIds)
              )
                (
                  b.sort (x: y: x < y) (
                    map (row: b.elemAt row 1) (solvedDb."roleMatch:${asmName}:${roleName}".rows or [ ])
                  )
                )
            )
              asm.roles.${roleName}
          ) acc (h.names asm.roles)
        )
          decl.assemblies.${asmName}
      )
      {
        members = [ ];
        errors = [ ];
      }
      (h.names decl.assemblies);

  memberFacts =
    members:
    b.concatMap (
      m:
      [
        [
          "scope"
          m.id
        ]
        [
          "node"
          m.id
        ]
        [
          "kind"
          "_member"
          m.id
        ]
        [
          "parent"
          m.id
          m.parent.id
        ]
        [
          "has"
          "krole:${m.kitName}:${m.roleName}"
          m.id
        ]
        [
          "has"
          "arole:${m.assemblyName}:${m.roleName}"
          m.id
        ]
      ]
      ++ map (anc: [
        "ancestor"
        m.id
        anc.id
      ]) (b.tail m.rup)
    ) members;

  # ── Ranked `settings` resolution per active `(aspectKey, scopeId)` via `reduce.layers` ──
  # Ranks: 0 (schema defaults) < 10 (root `set`) < 10 + depth (ancestor `set`)
  #      < 100 (scope `set`) < 200 (active aspect `use` bind) < 300 (scope `use` bind)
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

  schemaDefaults =
    schemaNode:
    b.listToAttrs (
      b.concatMap (
        sk:
        (
          entry:
          if t.isType entry then
            (
              ty:
              h.optional ty.hasDefault {
                name = sk;
                value = ty.default;
              }
            )
              (t.toType entry)
          else if h.isPlainAttrs entry then
            (
              sub:
              h.optional (sub != { }) {
                name = sk;
                value = sub;
              }
            )
              (schemaDefaults entry)
          else
            [ ]
        )
          schemaNode.${sk}
      ) (h.names schemaNode)
    );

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
                    ${sk} = valNode.${sk};
                  };
                  errors =
                    acc.errors
                    ++ t.checkWith decl.subtypes "aspect:${aKey}@${scope.id}" (path ++ [ sk ]) ty valNode.${sk};
                }
              else if ty.hasDefault then
                {
                  value = acc.value // {
                    ${sk} = ty.default;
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

  resolveSettingsFor =
    decl: activeByScope: scope: aKey: asp:
    if asp.settingsSchema == { } then
      {
        value = { };
        errors = [ ];
      }
    else
      (
        targetKey:
        (
          defaultLayer: ancSetLayers: selfSetLayers: aspUseLayers: selfUseLayers:
          (
            merged:
            (checked: {
              inherit (checked) value;
              errors =
                map (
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
              (checkSettingsNode decl aKey scope [ "settings" ] asp.settingsSchema merged.value)
          )
            (r.layers (defaultLayer ++ ancSetLayers ++ selfSetLayers ++ aspUseLayers ++ selfUseLayers))
        )
          (
            (
              defs:
              h.optional (defs != { }) {
                from = "default";
                aspect = aKey;
                origin = "default";
                value = {
                  rank = 0;
                  set = defs;
                };
              }
            )
              (schemaDefaults asp.settingsSchema)
          )
          (b.concatMap (anc: bindEntriesFor targetKey "set@${anc.id}" (10 + anc.depth) anc.set) (
            b.tail scope.rup
          ))
          (bindEntriesFor targetKey "set@${scope.id}" 100 scope.set)
          (b.concatMap (
            otherKey:
            bindEntriesFor targetKey "use:${otherKey}@${scope.id}" 200 (decl.aspects.${otherKey}.use or [ ])
            ++ bindEntriesFor targetKey "set:${otherKey}@${scope.id}" 100 (decl.aspects.${otherKey}.set or [ ])
          ) (activeByScope.${scope.id} or [ ]))
          (bindEntriesFor targetKey "use@${scope.id}" 300 scope.use)
      )
        "aspect:${aKey}";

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
              if !(sDecl ? at) then
                a2
              else
                (comp: {
                  rules = a2.rules ++ comp.rules;
                  exts = a2.exts // comp.exts;
                })
                  (sc.compile "sinkat_${kKey}_${sn}" [ "sinkAt:${kKey}:${sn}" ] sDecl.at)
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
      aspCompiled: asmCompiled: sinkCompiled: relRules:
      (
        allRules: allExts: allFacts:
        (
          solved:
          (
            hasFacts:
            (
              activeMap: activeByScope:
              (
                membersRes:
                (
                  allScopes:
                  (
                    settingsRes:
                    (undefList: {
                      inherit
                        solved
                        allScopes
                        hasFacts
                        ;
                      inherit (membersRes) members;
                      byId =
                        tree.byId
                        // b.listToAttrs (
                          map (m: {
                            name = m.id;
                            value = m;
                          }) membersRes.members
                        );
                      active = activeMap;
                      inherit activeByScope;
                      settings = b.mapAttrs (_: b.mapAttrs (_: x: x.value)) settingsRes;
                      undefined = undefList;
                      memberFacts = memberFacts membersRes.members;
                      activateErrors =
                        solved.errors
                        ++ membersRes.errors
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
                            value = resolveSettingsFor decl activeByScope tree.byId.${sid} aKey asp;
                          }) (b.filter (sid: activeMap.${aKey}.${sid} or false) (map (x: x.id) tree.scopes))
                        )
                      ) decl.aspects
                    )
                )
                  (tree.scopes ++ membersRes.members)
              )
                (spawnMembers decl tree solved.db)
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
          ++ relRules
          ++ (if relReadsHas relRules then bridgeHasRules decl else [ ])
        )
        (b.mapAttrs (
          _: fn: ts:
          fn (tree.scopeView.${b.elemAt ts 0} or (b.elemAt ts 0)) == true
        ) (aspCompiled.exts // asmCompiled.exts // sinkCompiled.exts))
        (tree.edbFacts ++ scopeControlFacts (droppedTargetSet decl tree.scopes) tree.scopes)
    )
      (compileAspectRules decl (droppedTargetSet decl tree.scopes))
      (compileAssemblyRoleRules decl)
      (compileSinkAtRules decl)
      (compileAllRelations decl.relations);
in
{
  inherit activate;
}
