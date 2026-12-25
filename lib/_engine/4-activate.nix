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

  S = {
    var = "S";
  };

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
  aspectKeyOf =
    ref:
    if ref ? __aspect then
      "aspect:${h.renderKind ref.__aspect.path}"
    else if ref ? __kitRole then
      "krole:${ref.__kitRole.kit}:${ref.__kitRole.role}"
    else if ref ? __assemblyRole then
      "arole:${ref.__assemblyRole.assembly}:${ref.__assemblyRole.role}"
    else
      null;

  # One rule, fact, or key per aspect or role in a list; other values are ignored.
  perTarget = f: b.concatMap (ref: (tk: h.optional (tk != null) (f tk)) (aspectKeyOf ref));
  unbound = map (ref: ref.__yenBind or ref);

  # A target that something drops is requested first, so a drop can still ban it.
  requestOf = dropped: tk: if dropped ? ${tk} then "req:${tk}" else "has:${tk}";

  # `head S` holds where `body S` holds and no `ban S` does.
  unaryRule = head: body: bans: {
    head = [
      head
      S
    ];
    pos = [
      [
        body
        S
      ]
    ];
    neg = map (ban: [
      ban
      S
    ]) bans;
    aggs = [ ];
  };

  # The rules of an aspect or role `holder` for its `use` and `drop` lists.
  holderRules =
    dropped: holder: uses: drops:
    perTarget (tk: unaryRule (requestOf dropped tk) "has:${holder}" [ ]) (unbound uses)
    ++ perTarget (tk: unaryRule "drop:${tk}" "has:${holder}" [ ]) drops.self
    ++ perTarget (tk: unaryRule "dropSub:${tk}" "has:${holder}" [ ]) drops.subtree;

  dropTargetRules = tk: [
    {
      head = [
        "drop:${tk}"
        S
      ];
      pos = [
        [
          "ancestor"
          S
          { var = "Anc"; }
        ]
        [
          "dropSub:${tk}"
          { var = "Anc"; }
        ]
      ];
      neg = [ ];
      aggs = [ ];
    }
    (unaryRule "has:${tk}" "req:${tk}" [ "drop:${tk}" ])
  ];

  noRules = {
    rules = [ ];
    exts = { };
  };
  gather = parts: {
    rules = b.concatMap (x: x.rules) parts;
    exts = b.foldl' (acc: x: acc // x.exts) { } parts;
  };

  compileAspectRules =
    decl: dropped:
    gather (
      h.mapAttrsToList (
        aKey: asp:
        (at: {
          rules =
            at.rules
            ++ holderRules dropped "aspect:${aKey}" asp.use {
              self = asp.dropSelf;
              subtree = asp.dropSubtree;
            }
            ++ (if dropped ? "aspect:${aKey}" then dropTargetRules "aspect:${aKey}" else [ ]);
          inherit (at) exts;
        })
          (
            if asp.hasExplicitAt then
              sc.compile "at_${aKey}" [ (requestOf dropped "aspect:${aKey}") ] asp.at
            else
              noRules
          )
      ) decl.aspects
    );

  perRole =
    decl: f:
    b.concatLists (
      h.mapAttrsToList (
        asmName: asm: h.mapAttrsToList (roleName: f asmName asm roleName) asm.roles
      ) decl.assemblies
    );

  # An assembly role and its kit role hold together, unless a drop bans one of them.
  compileAssemblyRoleRules =
    decl: dropped:
    (
      roles:
      roles
      // {
        rules =
          roles.rules
          ++ b.concatMap dropTargetRules (b.filter (tk: dropped ? ${tk}) (h.uniqStrings (roleTargets decl)));
      }
    )
      (
        gather (
          perRole decl (
            asmName: asm: roleName: role:
            (
              match: arole: krole:
              (at: {
                rules =
                  at.rules
                  ++ [
                    (unaryRule (requestOf dropped arole) match (h.optional (dropped ? ${krole}) "drop:${krole}"))
                    (unaryRule (requestOf dropped krole) match (h.optional (dropped ? ${arole}) "drop:${arole}"))
                  ]
                  ++ holderRules dropped arole (role.use or [ ]) (normDrop (role.drop or [ ]));
                inherit (at) exts;
              })
                (sc.compile "role_${asmName}_${roleName}" [ match ] role.at)
            )
              "roleMatch:${asmName}:${roleName}"
              "arole:${asmName}:${roleName}"
              "krole:${asm.kit}:${roleName}"
          )
        )
      );

  # Scope-level `use` and `drop` EDB facts from declared instances
  normDrop =
    drop:
    if drop ? self || drop ? subtree then
      {
        self = h.toList (drop.self or [ ]);
        subtree = h.toList (drop.subtree or [ ]);
      }
    else
      {
        self = h.toList drop;
        subtree = [ ];
      };
  dropRefs = drop: (norm: norm.self ++ norm.subtree) (normDrop drop);

  droppedTargetSet =
    decl: scopes:
    h.keySet (
      perTarget (tk: tk) (
        b.concatMap (asp: asp.dropSelf ++ asp.dropSubtree) (b.attrValues decl.aspects)
        ++ b.concatLists (
          perRole decl (
            _: _: _: role:
            dropRefs (role.drop or [ ])
          )
        )
        ++ b.concatMap (scope: dropRefs scope.drop) scopes
      )
    );

  scopeControlFacts =
    dropped:
    b.concatMap (
      scope:
      (
        drops:
        perTarget (tk: [
          (requestOf dropped tk)
          scope.id
        ]) (unbound scope.use)
        ++ perTarget (tk: [
          "drop:${tk}"
          scope.id
        ]) drops.self
        ++ perTarget (tk: [
          "dropSub:${tk}"
          scope.id
        ]) drops.subtree
      )
        (normDrop scope.drop)
    );

  roleTargets =
    decl:
    b.concatLists (
      perRole decl (
        asmName: asm: roleName: _: [
          "arole:${asmName}:${roleName}"
          "krole:${asm.kit}:${roleName}"
        ]
      )
    );
  hasTargets =
    decl: h.uniqStrings (map (aKey: "aspect:${aKey}") (h.names decl.aspects) ++ roleTargets decl);

  # Bridge rules `[ "has" tk S ] :- [ "has:${tk}" S ]` ONLY if a user rule reads 2-ary `has`!
  readsHas =
    rules:
    b.any (rule: b.any (a: b.head a == "has") rule.pos || b.any (a: b.head a == "has") rule.neg) rules;
  bridgeHasRules =
    decl:
    map (
      tk:
      unaryRule "has" "has:${tk}" [ ]
      // {
        head = [
          "has"
          tk
          S
        ];
      }
    ) (hasTargets decl);

  # The scope ids that a solved one-column relation holds, in key order.
  idsIn = db: rel: b.attrValues (db.${rel}.unary or { });

  # ── What later stages may ask: the facts, the solved `has` rows, and the solved relations ──
  modelOf =
    decl: tree: db:
    (targets: relRows: {
      hasFacts = b.concatMap (
        tk:
        b.concatMap (sid: [
          [
            "has"
            tk
            sid
          ]
          [
            "has:${tk}"
            sid
          ]
        ]) (idsIn db "has:${tk}")
      ) targets;
      edb =
        tree.edb
        // b.mapAttrs (_: tab: tab.rows) (b.intersectAttrs (h.keySet (map (tk: "has:${tk}") targets)) db)
        // relRows
        // {
          has = b.concatMap (
            tk:
            map (sid: [
              "has"
              tk
              sid
            ]) (idsIn db "has:${tk}")
          ) targets;
        };
      relFacts = b.concatLists (b.attrValues relRows);
    })
      (hasTargets decl)
      (
        b.mapAttrs (_: tab: tab.rows) (
          b.intersectAttrs (h.keySet (map (rel: "rel:${rel}") (h.names decl.relations))) db
        )
      );

  # ── Build direct role bindings on matched scopes `S` (zero synthetic `_member` scopes) & check cardinality ──
  buildMemberBindings =
    decl: tree: db:
    (roles: {
      bindings = b.concatMap (x: x.bindings) roles;
      errors = b.concatMap (x: x.errors) roles;
    })
      (
        perRole decl (
          asmName: asm: roleName: role:
          (
            ids:
            (count: {
              bindings = map (sid: {
                scope = tree.byId.${sid};
                assemblyName = asm.name;
                kitName = asm.kit;
                roleName = role.name;
                assemblyRef = asm.ref;
                roleRef = role.kitRoleRef;
                asmRoleRef = role.ref;
                roleSettings = role.settings;
                slots = asm.slots or { };
                roleUse = role.use or [ ];
                roleSet = role.set or [ ];
                roleDecl = role.decl;
                exportsSchema = role.exportsSchema;
              }) ids;
              errors =
                h.optional (count < role.min) (
                  h.errWith "assembly:${asmName}.${roleName}"
                    "role `${roleName}` in assembly `${asmName}` requires at least ${toString role.min} scope(s), got ${toString count}"
                    {
                      code = "role-cardinality";
                      assembly = asmName;
                      role = roleName;
                      inherit (role) min;
                      got = count;
                      fix = "widen `roles.${roleName}.at` so enough scopes match";
                    }
                )
                ++ h.optional (role.max != null && count > role.max) (
                  h.errWith "assembly:${asmName}.${roleName}"
                    "role `${roleName}` in assembly `${asmName}` allows at most ${toString role.max} scope(s), got ${toString count}"
                    {
                      code = "role-cardinality";
                      assembly = asmName;
                      role = roleName;
                      inherit (role) max;
                      got = count;
                      fix = "narrow `roles.${roleName}.at` to at most ${toString role.max} scope(s)";
                    }
                );
            })
              (b.length ids)
          )
            (b.sort b.lessThan (idsIn db "has:arole:${asmName}:${roleName}"))
        )
      );

  # ── Ranked `settings` resolution per active `(aspectKey, scopeId)` via `reduce.layers` / `ty.combine` ──
  # Ranks: 0 (schema defaults) < 10 (root `set`) < 10 + depth (ancestor `set`)
  #      < 100 (aspect `set`) < 150 (scope `set`) < 200 (active aspect `use` bind) < 300 (scope `use` bind)
  layersOf =
    origin: rank:
    b.concatMap (
      item:
      h.optional (item ? __yenBind) {
        from = origin;
        aspect = aspectKeyOf item.__yenBind;
        inherit origin;
        value = {
          inherit rank;
          set = item.settings;
        };
      }
    );

  # The bound refs that a scope sees. `below` is the part its descendants see too.
  bindsOf =
    binders: activeAt: rolesAt: scope: above:
    (active: roles: inherited: {
      below = b.concatLists [
        inherited
        (layersOf "set@${scope.id}" (10 + scope.depth) scope.set)
        (b.concatMap (
          x: layersOf "set:${x.aKey}@${scope.id}" (10 + scope.depth) binders.${x.aKey}.set
        ) active)
        (b.concatMap (
          bnd:
          layersOf "roleSet:${bnd.assemblyName}.${bnd.roleName}@${scope.id}" (10 + scope.depth) bnd.roleSet
        ) roles)
      ];
      byAspect = b.groupBy (layer: toString layer.aspect) (
        b.concatLists [
          inherited
          (b.concatMap (x: layersOf "set:${x.aKey}@${scope.id}" 100 binders.${x.aKey}.set) active)
          (layersOf "set@${scope.id}" 150 scope.set)
          (b.concatMap (x: layersOf "use:${x.aKey}@${scope.id}" 200 binders.${x.aKey}.use) active)
          (b.concatMap (
            bnd: layersOf "roleUse:${bnd.assemblyName}.${bnd.roleName}@${scope.id}" 225 bnd.roleUse
          ) roles)
          (b.concatMap (
            bnd: layersOf "roleSet:${bnd.assemblyName}.${bnd.roleName}@${scope.id}" 250 bnd.roleSet
          ) roles)
          (layersOf "use@${scope.id}" 300 scope.use)
        ]
      );
    })
      (b.filter (x: binders ? ${x.aKey}) (activeAt.${scope.id} or [ ]))
      (rolesAt.${scope.id} or [ ])
      (if above == null then [ ] else above.below);

  isGroup = entry: !(t.isType entry) && h.isPlainAttrs entry;

  # One setting: `values` holds the resolved layers of its group.
  checkSetting =
    cx: path: ty: values: sk:
    if values ? ${sk} then
      {
        value = t.applyDefaults ty values.${sk};
        errors = t.checkWith cx.subtypes "aspect:${cx.aKey}@${cx.scope}" path ty values.${sk};
      }
    else if ty.hasDefault then
      {
        value = t.applyDefaults ty ty.default;
        errors = [ ];
      }
    else
      {
        value = null;
        errors = [
          (h.errWith "aspect:${cx.aKey}@${cx.scope}"
            "missing required setting `${h.renderKind (b.tail path)}` for aspect `${cx.aKey}` at `${cx.scope}`"
            {
              code = "missing-setting";
              aspect = cx.aKey;
              inherit (cx) scope;
              inherit path;
              fix = "supply `${h.renderKind (b.tail path)}` via `set` or `${cx.aKey} { ... }`";
            }
          )
        ];
      };

  layeredSetting =
    cx: path: ty: layers: sk:
    if layers == [ ] then
      checkSetting cx path ty (
        if ty.combine == null && ty.hasDefault then { ${sk} = ty.default; } else { }
      ) sk
    else if ty.combine != null then
      (red: {
        value = t.applyDefaults ty red.value;
        errors =
          map (
            e:
            e
            // {
              aspect = cx.aKey;
              scope = cx.scope;
            }
          ) red.errors
          ++ t.checkWith cx.subtypes "aspect:${cx.aKey}@${cx.scope}" path ty red.value;
      })
        (
          ty.combine (
            map (l: {
              inherit (l) from aspect origin;
              value = l.value.set.${sk};
            }) layers
          )
        )
    else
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
                aspect = cx.aKey;
                scope = cx.scope;
              }
            ) merged.errors
            ++ checked.errors;
        })
          (checkSetting cx path ty merged.value sk)
      )
        (
          r.layers (
            h.optional ty.hasDefault {
              from = "default";
              aspect = cx.aKey;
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
            ) layers
          )
        );

  resolveSettings =
    cx: path: schemaNode: layers:
    h.joinResults [ ] (
      b.mapAttrs (
        sk: entry:
        (
          matching:
          if isGroup entry then
            resolveSettings cx (path ++ [ sk ]) entry (
              map (
                l:
                l
                // {
                  value = l.value // {
                    set = l.value.set.${sk};
                  };
                }
              ) (b.filter (l: h.isPlainAttrs l.value.set.${sk}) matching)
            )
          else
            layeredSetting cx (path ++ [ sk ]) (t.toType entry) matching sk
        )
          (b.filter (l: h.isPlainAttrs l.value.set && l.value.set ? ${sk}) layers)
      ) schemaNode
    );

  # The settings of one aspect per active scope. A scope without binds shares the schema defaults.
  settingsOf =
    decl: binds: aKey: asp: ids:
    (
      cx: plain:
      b.listToAttrs (
        map (sid: {
          name = sid;
          value =
            (
              layers:
              if layers == [ ] && plain.errors == [ ] then
                plain
              else
                resolveSettings (cx // { scope = sid; }) [ "settings" ] asp.settingsSchema layers
            )
              (if asp.settingsSchema == { } then [ ] else binds.${sid}.byAspect."aspect:${aKey}" or [ ]);
        }) ids
      )
    )
      {
        inherit (decl) subtypes;
        inherit aKey;
      }
      (
        resolveSettings {
          inherit (decl) subtypes;
          inherit aKey;
          scope = "";
        } [ "settings" ] asp.settingsSchema [ ]
      );

  # ── Compile `at` on sinks and on their forwards ──
  compileForwards =
    kKey: sn: dir: targets:
    b.concatLists (
      h.mapAttrsToList (
        target: spec:
        if spec ? at && h.isForwardSpec spec && s.isSelector spec.at then
          [
            (sc.compile "sink${dir}_${kKey}_${sn}_${target}" [
              "sinkIntoAt:${kKey}:${sn}:${dir}:${target}"
            ] spec.at)
          ]
        else
          [ ]
      ) targets
    );

  compileSinkAtRules =
    decl:
    gather (
      b.concatLists (
        h.mapAttrsToList (
          kKey: kd:
          b.concatLists (
            h.mapAttrsToList (
              sn: sDecl:
              (
                if sDecl ? at then
                  [ (sc.compile "sinkat_${kKey}_${sn}" [ "sinkAt:${kKey}:${sn}" ] sDecl.at) ]
                else
                  [ ]
              )
              ++ (if b.isAttrs (sDecl.into or null) then compileForwards kKey sn "into" sDecl.into else [ ])
              ++ (
                if b.isAttrs (sDecl.intoParent or null) then
                  compileForwards kKey sn "intoParent" sDecl.intoParent
                else
                  [ ]
              )
            ) kd.sinks
          )
        ) decl.kinds
      )
    );

  # ── Main Stage 4 activation entrypoint ──
  solveActivation =
    decl: tree: busyScopes: relations:
    (
      dropped:
      (
        aspects: roles: sinks: control:
        d.solve
          {
            ext = b.mapAttrs (
              _: fn: ts:
              fn (tree.scopeView.${b.head ts} or (b.head ts)) == true
            ) (aspects.exts // roles.exts // sinks.exts);
            edb = tree.edb // b.groupBy b.head control;
            facts = tree.edbFacts ++ control;
          }
          (
            aspects.rules
            ++ roles.rules
            ++ sinks.rules
            ++ relations.rules
            ++ (if readsHas (relations.rules ++ sinks.rules ++ aspects.rules) then bridgeHasRules decl else [ ])
          )
      )
        (compileAspectRules decl dropped)
        (compileAssemblyRoleRules decl dropped)
        (compileSinkAtRules decl)
        (scopeControlFacts dropped busyScopes)
    )
      (droppedTargetSet decl busyScopes);

  resultOf =
    decl: tree: solved: relationErrors: activeIds: activeAt: members:
    (settings: {
      inherit solved activeAt;
      model = modelOf decl tree solved.db;
      memberBindings = members.bindings;
      inherit (tree) byId;
      active = (off: b.mapAttrs (_: ids: off // h.keySet ids) activeIds) (
        b.mapAttrs (_: _: false) tree.byId
      );
      settings = b.mapAttrs (_: b.mapAttrs (_: x: x.value)) settings;
      undefined = map (a: {
        aspect = b.substring 4 (b.stringLength (b.head a) - 4) (b.head a);
        scope = b.elemAt a 1;
      }) (b.filter (a: h.hasPrefix "has:" (b.head a)) solved.model.undefined);
      activateErrors =
        solved.errors
        ++ relationErrors
        ++ members.errors
        ++ b.concatLists (
          h.mapAttrsToList (aKey: _: b.concatMap (x: x.errors) (b.attrValues settings.${aKey})) (
            h.filterAttrs (_: asp: asp.settingsSchema != { }) decl.aspects
          )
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
              if b.isString aspRef && decl.aspects ? ${aspRef} then "aspect:${aspRef}" else d2.hasTargetKey aspRef
            }"
            (if h.isScope scopeRef then scopeRef.__scope.id else toString scopeRef)
          ];
    })
      (
        (binds: b.mapAttrs (aKey: asp: settingsOf decl binds aKey asp activeIds.${aKey}) decl.aspects) (
          tree.inheritDown (
            bindsOf (h.filterAttrs (
              _: asp: b.any (item: item ? __yenBind) (asp.set ++ asp.use)
            ) decl.aspects) activeAt (b.groupBy (bnd: bnd.scope.id) members.bindings)
          )
        )
      );

  activate =
    decl: tree:
    (
      relations:
      (
        solved:
        (
          activeIds:
          resultOf decl tree solved relations.errors activeIds
            # the active aspects per scope id, in aspect order
            (b.groupBy (x: x.sid) (
              b.concatLists (
                h.mapAttrsToList (
                  aKey:
                  map (sid: {
                    inherit aKey sid;
                  })
                ) activeIds
              )
            ))
            (buildMemberBindings decl tree solved.db)
        )
          (b.mapAttrs (aKey: _: idsIn solved.db "has:aspect:${aKey}") decl.aspects)
      )
        (
          solveActivation decl tree (b.filter (
            scope: scope.use != [ ] || scope.drop != [ ]
          ) tree.scopes) relations
        )
    )
      (compileAllRelations decl.relations);
in
{
  inherit activate;
}
