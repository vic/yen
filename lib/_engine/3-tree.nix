# Stage 3: Stratified instance data evaluation, typed field checks & `derive`,
# `spawns` & nested-kind scope tree expansion, and EDB fact extraction for Datalog.
self:
let
  b = builtins;
  h = self._core.helpers;
  t = self._core.types;
  s = self._core.select;
  g = self._core.graphs;
  d2 = self._engine."2-declare";

  # Reserved instance meta keys (allowed alongside declared `fields` & nested child kinds)
  instMetaKeys = [
    "use"
    "drop"
    "set"
    "order"
  ];

  # ── Stage 3a: Typed instance data resolution (runs strictly BEFORE `spawns`) ──
  # The fields of a kind are planned once. An instance pays only for the fields it gives:
  # `fixed` holds the value of every absent field, `defaultOk` says which defaults pass their type.
  planField = subtypes: node: {
    ty = t.toType node;
    valid = t.validOf subtypes node;
  };

  fieldClass =
    node:
    if node ? __kind then
      "required"
    else if node.__yenType or false then
      if node.deriveFn != null then
        "derived"
      else if node.hasDefault then
        "defaulted"
      else
        "required"
    else if h.isPlainAttrs node then
      "group"
    else
      "untyped";

  planFields =
    subtypes: path: schema:
    (
      classes:
      (only: typed: groups: {
        inherit
          schema
          path
          typed
          groups
          ;
        plain = b.removeAttrs schema (classes.group or [ ]);
        # a composite type fills the values inside; a scalar default only replaces a null
        fills = h.filterAttrs (_: fill: fill != null) (
          b.mapAttrs (_: t.fillOf) (h.filterAttrs (_: node: node ? outerKind) schema)
        );
        nullFills = b.mapAttrs (_: ty: t.applyDefaults ty null) (
          h.filterAttrs (_: node: !(node ? outerKind) && node.hasDefault or false) schema
        );
        combined = h.filterAttrs (_: p: p.ty.combine != null) typed;
        derived = b.intersectAttrs (only "derived") typed;
        required = only "required";
        defaultOk = b.mapAttrs (k: ty: typed.${k}.valid ty.default) (only "defaulted");
        fixed =
          b.mapAttrs (_: _: null) (b.removeAttrs schema (classes.group or [ ]))
          // b.mapAttrs (_: ty: t.applyDefaults ty ty.default) (only "defaulted");
      })
        (class: b.removeAttrs schema (b.concatLists (b.attrValues (b.removeAttrs classes [ class ]))))
        (b.mapAttrs (_: planField subtypes) (
          b.removeAttrs schema ((classes.group or [ ]) ++ (classes.untyped or [ ]))
        ))
        (
          b.mapAttrs (k: planFields subtypes (path ++ [ k ])) (
            b.intersectAttrs (h.keySet (classes.group or [ ])) schema
          )
        )
    )
      (b.groupBy (k: fieldClass schema.${k}) (b.attrNames schema));

  # The errors of one field, computed only when some field of the instance is wrong.
  fieldErrors =
    subtypes: from: plan: raw: derived: groups: k:
    (
      path:
      if groups ? ${k} then
        groups.${k}.errors
      else if !(plan.typed ? ${k}) then
        [ ]
      else if raw ? ${k} then
        t.checkWith subtypes from path plan.typed.${k}.ty raw.${k}
      else if derived ? ${k} then
        t.checkWith subtypes from path plan.typed.${k}.ty derived.${k}
      else if plan.typed.${k}.ty.hasDefault then
        t.checkWith subtypes from path plan.typed.${k}.ty plan.typed.${k}.ty.default
      else
        [
          (h.errWith from "missing required field `${h.renderKind path}`" {
            code = "missing-field";
            inherit path;
            want = plan.typed.${k}.ty.desc;
            fix = "set `${h.renderKind path}` on `${from}`";
          })
        ]
    )
      (plan.path ++ [ k ]);

  # Checks the given fields with one call each; absent fields cost none.
  allValid =
    plan: raw: derived: groups:
    b.removeAttrs plan.required (b.attrNames raw) == { }
    && !(b.elem false (b.attrValues (b.removeAttrs plan.defaultOk (b.attrNames raw))))
    && b.all (k: plan.typed.${k}.valid raw.${k}) (b.attrNames (b.intersectAttrs plan.typed raw))
    && b.all (k: plan.typed.${k}.valid derived.${k}) (b.attrNames derived)
    && b.all (group: group.errors == [ ]) (b.attrValues groups);

  evalFields =
    subtypes: from: inst: plan: raw:
    (derived: groups: {
      value =
        plan.fixed
        // derived
        // b.intersectAttrs plan.plain raw
        // b.mapAttrs (
          k: default: if (raw.${k} or derived.${k}) == null then default else raw.${k} or derived.${k}
        ) (b.intersectAttrs (derived // raw) plan.nullFills)
        // b.mapAttrs (k: fill: fill (raw.${k} or derived.${k})) (
          b.intersectAttrs (derived // raw) plan.fills
        )
        // b.mapAttrs (_: group: group.value) groups;
      errors =
        if allValid plan raw derived groups then
          [ ]
        else
          b.concatMap (fieldErrors subtypes from plan raw derived groups) (b.attrNames plan.schema);
    })
      (b.mapAttrs (_: p: p.ty.deriveFn inst) (b.removeAttrs plan.derived (b.attrNames raw)))
      (b.mapAttrs (k: group: evalGroup subtypes from inst group (raw.${k} or { })) plan.groups);

  evalGroup =
    subtypes: from: inst: plan: raw:
    if !(h.isPlainAttrs raw) then
      {
        value = { };
        errors = [
          (h.errWith from "field group `${h.renderKind plan.path}` must be an attrset" {
            code = "type-mismatch";
            inherit (plan) path;
            got = b.typeOf raw;
            fix = "supply an attribute set for `${h.renderKind plan.path}`";
          })
        ];
      }
    else
      (
        res:
        res
        // {
          errors =
            map (
              k:
              h.errWith from "unknown field `${h.renderKind (plan.path ++ [ k ])}`" {
                code = "unknown-field";
                path = plan.path ++ [ k ];
                near = h.near k (h.names plan.schema);
                want = h.names plan.schema;
                fix = "declare the field in `yen.kinds.<kind>.fields` or fix the typo";
              }
            ) (b.attrNames (b.removeAttrs raw (b.attrNames plan.schema)))
            ++ res.errors;
        }
      )
        (evalFields subtypes from inst plan raw);

  # Join a per-parent override into the base data: a field with a `combine` reducer combines both
  # values, a group joins per field, and any other field is replaced.
  overrideFields =
    plan: base: override:
    (joined: joined // { value = base // override // joined.value; }) (
      h.joinResults [ ] (
        b.mapAttrs (
          k: p:
          if base.${k} == null then plainValue override.${k} else combineValues p.ty base.${k} override.${k}
        ) (b.intersectAttrs base (b.intersectAttrs override plan.combined))
        // b.mapAttrs (
          k: group:
          if h.isPlainAttrs base.${k} && h.isPlainAttrs override.${k} then
            overrideFields group base.${k} override.${k}
          else
            plainValue override.${k}
        ) (b.intersectAttrs base (b.intersectAttrs override plan.groups))
      )
    );
  plainValue = value: {
    inherit value;
    errors = [ ];
  };
  combineValues =
    ty: base: override:
    ty.combine [
      {
        from = "base";
        aspect = "base";
        origin = "base";
        value = base;
      }
      {
        from = "override";
        aspect = "override";
        origin = "override";
        value = override;
      }
    ];

  # Everything an instance of one kind needs, computed once per kind.
  kindInfo = decl: kKey: kd: {
    inherit (kd) path fields;
    childKinds = kd.childKinds or [ ];
    plan = planFields decl.subtypes [ ] kd.fields;
    noKids = h.genAttrs (kd.childKinds or [ ]) (_: { });
    allowed = h.names kd.fields ++ instMetaKeys ++ (kd.childKinds or [ ]);
    isSound = b.all (soundField decl.subtypes) (b.attrValues kd.fields);
    supers = decl.supertypes.${kKey} or [ kKey ];
    redact = t.redactorOf kd.fields;
    facts = b.mapAttrs (k: factField [ k ]) kd.fields;
  };
  soundField =
    subtypes: node:
    if t.isType node then
      t.soundOf subtypes node
    else
      !(h.isPlainAttrs node) || b.all (soundField subtypes) (b.attrValues node);

  evalInstance =
    cx: kKey: instName: raw:
    (
      info: from:
      (
        # Lazy fixpoint for `types.derive` reading sibling fields or `self.name`!
        res: {
          data = res.value;
          use = h.toList (raw.use or [ ]);
          drop = raw.drop or [ ];
          set = h.toList (raw.set or [ ]);
          order = raw.order or null;
          nestedRaw = info.noKids // b.intersectAttrs info.noKids raw;
          errors =
            map (
              k:
              h.errWith from "unknown field `${k}` on kind `${kKey}`" {
                code = "unknown-field";
                kind = kKey;
                path = [ k ];
                near = h.near k info.allowed;
                want = info.allowed;
                fix = "declare `yen.kinds.${kKey}.fields.${k}` or check the spelling";
              }
            ) (b.attrNames (b.removeAttrs raw info.allowed))
            ++ res.errors;
        })
        (
          h.fix (
            res:
            evalFields cx.subtypes from (
              res.value
              // {
                name = instName;
                kind = info.path;
              }
            ) info.plan (b.intersectAttrs info.fields raw)
          )
        )
    )
      cx.kinds.${kKey}
      "${kKey}:${instName}";

  normProviderSpec =
    pv:
    if b.isAttrs pv && pv ? value && !(h.isCallable pv) then
      {
        reads = map (r: b.head r.__field.path) (b.filter h.isFieldRef (pv.reads or [ ]));
        fn = pv.value;
      }
    else
      {
        reads = [ ];
        fn = pv;
      };

  callProvider =
    arg: fn:
    if !(h.isCallable fn) then
      fn
    else
      (fa: if fa == { } then fn arg else fn (b.intersectAttrs fa arg)) (h.fnArgs fn);

  isStaticAst =
    ast:
    if
      b.elem ast.__sel [
        "bool"
        "kind"
        "instance"
        "where"
        "pred"
      ]
    then
      true
    else if ast.__sel == "all" || ast.__sel == "any" then
      b.all isStaticAst ast.items
    else if ast.__sel == "not" || ast.__sel == "via" then
      isStaticAst ast.item
    else
      false;

  collectProviderRoles =
    decl:
    b.concatLists (
      h.mapAttrsToList (
        _: asm:
        b.concatLists (
          h.mapAttrsToList (
            _: roleObj:
            h.optional (
              (roleObj.provides.fields or { }) != { }
              && !(s.hasDownward roleObj.at)
              && isStaticAst (s.toAst roleObj.at)
              && roleObj.errors == [ ]
            ) { inherit asm roleObj; }
          ) asm.roles
        )
      ) decl.assemblies
    );

  applyFieldProviders =
    decl: tk: instName: rawObj: matchingProviders:
    (
      writesByField:
      (
        providedFields:
        (
          edges:
          (
            depG:
            (
              selfLoops: cyclicSccs:
              if selfLoops != [ ] || cyclicSccs != [ ] then
                (cycleFields: {
                  raw = rawObj;
                  errors = [
                    (h.errWith "${tk}:${instName}"
                      "cyclic data provider dependency on `${tk}:${instName}`: ${b.concatStringsSep ", " cycleFields}"
                      {
                        code = "data-provider-cycle";
                        kind = tk;
                        instance = instName;
                        fields = cycleFields;
                        fix = "break the dependency cycle across `provides.fields`";
                      }
                    )
                  ];
                })
                  (h.uniq (selfLoops ++ b.concatLists cyclicSccs))
              else
                (
                  evalOrder:
                  b.foldl'
                    (
                      acc: fName:
                      (
                        writes: fSchema:
                        (
                          ty: hasCombine: hasBase:
                          if !hasBase && b.length writes == 1 then
                            (
                              w:
                              (arg: {
                                raw = acc.raw // {
                                  ${fName} = callProvider arg w.fn;
                                };
                                errors = acc.errors;
                              })
                                (
                                  acc.raw
                                  // {
                                    inherit (w) settings slots;
                                    name = instName;
                                    inst = acc.raw;
                                  }
                                )
                            )
                              (b.head writes)
                          else if hasCombine then
                            (comb: {
                              raw = acc.raw // {
                                ${fName} = comb.value;
                              };
                              errors = acc.errors ++ comb.errors;
                            })
                              (
                                ty.combine (
                                  h.optional hasBase {
                                    from = "instance";
                                    aspect = "instance";
                                    origin = "${tk}:${instName}";
                                    value = acc.raw.${fName};
                                  }
                                  ++ map (w: {
                                    from = w.origin;
                                    aspect = w.origin;
                                    origin = w.origin;
                                    value = callProvider (
                                      acc.raw
                                      // {
                                        inherit (w) settings slots;
                                        name = instName;
                                        inst = acc.raw;
                                      }
                                    ) w.fn;
                                  }) writes
                                )
                              )
                          else
                            {
                              raw = acc.raw;
                              errors = acc.errors ++ [
                                (h.errWith "${tk}:${instName}" "conflicting writes to field `${fName}` on `${tk}:${instName}`" {
                                  code = "two-answers";
                                  kind = tk;
                                  instance = instName;
                                  path = [ fName ];
                                  fix = "remove duplicate `provides.fields.${fName}` or declare `yen.types.combine` on `${tk}.fields.${fName}`";
                                })
                              ];
                            }
                        )
                          (if fSchema != null && t.isType fSchema then t.toType fSchema else null)
                          (fSchema != null && t.isType fSchema && (t.toType fSchema).combine != null)
                          (acc.raw ? ${fName})
                      )
                        writesByField.${fName}
                        (decl.kinds.${tk}.fields.${fName} or null)
                    )
                    {
                      raw = rawObj;
                      errors = [ ];
                    }
                    evalOrder
                )
                  (b.filter (f: b.elem f providedFields) (h.reverse (g.topo depG)))
            )
              (b.filter (f: b.elem f (depG.${f} or [ ])) providedFields)
              (b.filter (comp: b.length comp > 1) (g.sccs depG))
          )
            (h.genAttrs providedFields (_: [ ]) // g.fromEdges edges)
        )
          (
            b.concatMap (
              fName:
              map (d: {
                from = fName;
                to = d;
              }) (b.filter (d: b.elem d providedFields) (h.uniq (b.concatMap (w: w.deps) writesByField.${fName})))
            ) providedFields
          )
      )
        (h.names writesByField)
    )
      (
        b.groupBy (w: w.field) (
          b.concatMap (
            pr:
            map (
              fName:
              (
                np:
                (fnArgNames: {
                  field = fName;
                  origin = "assembly:${pr.asm.name}.${pr.roleObj.name}";
                  settings = pr.roleObj.settings;
                  slots = pr.asm.slots or { };
                  fn = np.fn;
                  deps = h.uniq (fnArgNames ++ np.reads);
                })
                  (if h.isCallable np.fn then b.attrNames (h.fnArgs np.fn) else [ ])
              )
                (normProviderSpec pr.roleObj.provides.fields.${fName})
            ) (h.names pr.roleObj.provides.fields)
          ) matchingProviders
        )
      );

  evalTopInstance =
    cx: static: providerRoles: tk: name: raw:
    if !(h.isPlainAttrs raw) then
      {
        data = { };
        use = [ ];
        drop = [ ];
        set = [ ];
        order = null;
        nestedRaw = { };
        errors = [
          (h.errWith "${tk}:${name}" "instance `yen.${tk}.${name}` must be an attrset" {
            code = "bad-instance";
            fix = "write `yen.${tk}.${name} = { ... };`";
          })
        ];
      }
    else if providerRoles == [ ] then
      evalInstance cx tk name raw
    else
      (
        matching:
        if matching == [ ] then
          evalInstance cx tk name raw
        else
          (
            provided:
            (inst: inst // { errors = provided.errors ++ inst.errors; }) (evalInstance cx tk name provided.raw)
          )
            (applyFieldProviders cx.decl tk name raw matching)
      )
        (
          (ref: b.filter (pr: s.evalStatic static ref pr.roleObj.at) providerRoles) (
            d2.mkInstRef cx.kinds.${tk}.path name
          )
        );

  evalTopInstances =
    cx:
    (
      declared:
      (
        rawByKind: providerRoles:
        (byKind: {
          inherit byKind;
          errors = b.concatMap (
            tk: declared.${tk}.errors ++ b.concatMap (inst: inst.errors) (b.attrValues byKind.${tk})
          ) cx.decl.topKindNames;
        })
          (
            (static: b.mapAttrs (tk: b.mapAttrs (evalTopInstance cx static providerRoles tk)) rawByKind) {
              instData = rawByKind;
              inherit (cx) subtypes supertypes;
            }
          )
      )
        (b.mapAttrs (_: m: if b.isAttrs m.value then m.value else { }) declared)
        (collectProviderRoles cx.decl)
    )
      (h.genAttrs cx.decl.topKindNames (tk: cx.decl.section tk { }));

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

  combineSpawned =
    cx: kindKey: instName: base: entry:
    (
      comb:
      (inst: inst // { errors = comb.errors ++ inst.errors; }) (
        evalInstance cx kindKey instName (
          comb.value
          // {
            use = base.use ++ h.toList (entry.use or [ ]);
            drop = entry.drop or base.drop;
            set = base.set ++ h.toList (entry.set or [ ]);
            order = entry.order or base.order;
          }
        )
      )
    )
      (overrideFields cx.kinds.${kindKey}.plan base.data (stripSpawnRaw entry));

  # The top-level pass already reports the errors of each declared instance.
  # A spawned copy keeps only the errors its own override adds, so each error is reported once.
  newErrors =
    base: inst:
    if inst.errors == [ ] then
      inst
    else
      inst // { errors = b.filter (e: !(b.elem e base.errors)) inst.errors; };

  resolveSpawned =
    cx: kindKey: name: entry:
    (
      base:
      if base == null then
        evalInstance cx kindKey name (stripSpawnRaw entry)
      else if !(h.isInstRef entry) then
        newErrors base (
          if h.isPlainAttrs entry then
            combineSpawned cx kindKey name base entry
          else
            evalInstance cx kindKey name (stripSpawnRaw entry)
        )
      else if base.errors != [ ] then
        base // { errors = [ ]; }
      else if cx.kinds.${kindKey}.isSound && stripSpawnRaw entry == { } then
        base
      else
        combineSpawned cx kindKey entry.__inst.name base entry // { inherit (base) nestedRaw; }
    )
      (cx.topInsts.${kindKey}.${if h.isInstRef entry then entry.__inst.name else name} or null);

  viewVal =
    instData: v:
    if !(b.isAttrs v) then
      if b.isList v then map (viewVal instData) v else v
    else if v ? __inst then
      viewVal instData (instData.${h.renderKind v.__inst.kind}.${v.__inst.name} or { }) // v
    else if h.isOpaqueLeaf v then
      v
    else
      b.mapAttrs (_: viewVal instData) v;

  # The public record of a scope: its data with the refs filled in, and its ancestors' records.
  viewOf =
    instData: scope: parent:
    h.fix (
      view:
      viewVal instData scope.data
      // {
        inherit (scope)
          __scope
          __instRef
          _key
          id
          kind
          name
          depth
          ;
        inherit parent;
        up = (if parent == null then [ ] else parent.up) ++ [ view ];
        rup = [ view ] ++ (if parent == null then [ ] else parent.rup);
        ref = scope.__instRef;
      }
    );

  # One value per scope id, built from the scope and the value of its parent (null at the root).
  inheritDown =
    scopes: f:
    h.fix (
      byId:
      b.listToAttrs (
        map (scope: {
          name = scope.id;
          value = f scope (if scope.parent == null then null else byId.${scope.parent.id});
        }) scopes
      )
    );

  instEntryData =
    instDataByKind: entry:
    if h.isInstRef entry then
      (instDataByKind.${h.renderKind entry.__inst.kind}.${entry.__inst.name} or { })
      // (stripSpawnRaw entry)
    else if b.isAttrs entry then
      entry
    else
      { };

  # A `spawns.<kind>` entry is compiled once per kind into `scope: view: { matched; errors; }`.
  spawnError = error: extra: scope: _: {
    matched = { };
    errors = [ (h.errWith scope.id error extra) ];
  };

  downwardError =
    extra:
    spawnError
      "selector in `spawns` uses a downward axis (`child`/`has`/`sibling`), violating spawn stratification"
      (
        {
          code = "spawn-stratification";
          fix = "use only data fields and upward axes (`parent`/`under`/`nearest`/`via`) in `spawns` selectors";
        }
        // extra
      );

  # `yen.matching` and `yen.pointing` share their argument checks.
  overInstances =
    fn: spec: run:
    if !(h.isFieldRef (spec.field or null)) then
      spawnError "`yen.${fn}` expects a field ref (`yen.kinds.<k>.fields.<f>`)" {
        code = "bad-field-ref";
        fix = "pass `yen.kinds.<kind>.fields.<field>` to `yen.${fn}`";
      }
    else if !(b.isAttrs (spec.instances or null)) then
      spawnError "`yen.${fn}` expects an attrset of instances" {
        code = "bad-spawns";
        got = b.typeOf (spec.instances or null);
        fix = "pass `yen.<kind>` or `{ <name> = <instance>; }` to `yen.${fn}`";
      }
    else
      run spec.instances;

  fieldOf =
    cx: spec: entry:
    h.getAt spec.field.__field.path (instEntryData cx.instData entry);

  spawnMatching =
    cx: spec: instances:
    (
      sels:
      (downward: scope: view: {
        matched = b.intersectAttrs (h.filterAttrs (
          name: sel: !downward.${name} && s.evalStatic cx scope sel
        ) sels) instances;
        errors = b.concatMap (instance: (downwardError { inherit instance; } scope view).errors) (
          b.filter (name: downward.${name}) (b.attrNames sels)
        );
      })
        (b.mapAttrs (_: s.hasDownward) sels)
    )
      (h.filterAttrs (_: sel: sel != null) (b.mapAttrs (_: fieldOf cx spec) instances));

  # The instances by the scope they point to, so a parent finds its children with one lookup.
  pointKey =
    kind: name:
    b.toJSON [
      kind
      name
    ];
  spawnPointing =
    cx: spec: instances:
    (byTarget: scope: _: {
      matched = byTarget.${pointKey scope.kind scope.name} or { };
      errors = [ ];
    })
      (
        b.mapAttrs (_: b.listToAttrs) (
          b.groupBy (x: x.target) (
            b.concatLists (
              h.mapAttrsToList (
                name: value:
                b.concatMap (
                  v:
                  h.optional (v ? __inst || v ? __scope) {
                    inherit name value;
                    target =
                      if v ? __inst then pointKey v.__inst.kind v.__inst.name else pointKey v.__scope.kind v.__scope.name;
                  }
                ) (h.toList (fieldOf cx spec value))
              ) instances
            )
          )
        )
      );

  spawnSelecting =
    cx: kindKey: sel:
    if s.hasDownward sel then
      downwardError { kind = kindKey; }
    else
      (refs: scope: _: {
        matched = h.filterAttrs (
          _: ref:
          s.evalStatic cx (h.fix (
            cand:
            ref
            // {
              parent = scope;
              rup = [ cand ] ++ scope.rup;
            }
          )) sel
        ) refs;
        errors = [ ];
      })
        (b.mapAttrs (name: _: d2.mkInstRef cx.kinds.${kindKey}.path name) (cx.topInsts.${kindKey} or { }));

  spawnCalling =
    target: spawn: scope: view:
    (
      found:
      if b.isAttrs found then
        {
          matched = found;
          errors = [ ];
        }
      else
        spawnError "`spawns.${target}` must return an attrset" {
          code = "bad-spawns";
          got = b.typeOf found;
          fix = "return `{ <name> = <instance>; }` from `spawns.${target}`";
        } scope view
    )
      (if b.isFunction spawn then spawn view else spawn);

  spawnerOf =
    cx: path: target: spawn:
    (kindKey: {
      inherit kindKey;
      run =
        if !(cx.kinds ? ${kindKey}) then
          spawnError "`spawns.${target}` refers to unknown kind `${target}`" {
            code = "unknown-kind";
            near = h.near target (h.names cx.kinds);
            fix = "declare `yen.kinds.${target}`";
          }
        else if spawn ? __yenSpawnMatch then
          overInstances "matching" spawn.__yenSpawnMatch (spawnMatching cx spawn.__yenSpawnMatch)
        else if spawn ? __yenSpawnPoint then
          overInstances "pointing" spawn.__yenSpawnPoint (spawnPointing cx spawn.__yenSpawnPoint)
        else if s.isSelector spawn then
          spawnSelecting cx kindKey spawn
        else
          spawnCalling target spawn;
    })
      (
        if cx.kinds ? ${h.renderKind (path ++ [ target ])} then
          h.renderKind (path ++ [ target ])
        else
          target
      );

  # Children by `order`, then by id.
  inOrder =
    kids:
    if b.length kids < 2 then
      kids
    else
      map (key: b.elemAt kids (b.elemAt key 2)) (
        b.sort b.lessThan (
          b.genList (i: [
            (b.elemAt kids i).order
            (b.elemAt kids i).scope.id
            i
          ]) (b.length kids)
        )
      );

  expandChildren =
    cx: scope: view:
    (
      spawned: nested:
      (kids: {
        direct = map (kid: kid.scope) kids;
        scopes = b.concatMap (kid: [ kid.scope ] ++ kid.descendants) kids;
        errors = b.concatMap (x: x.errors) spawned ++ b.concatMap (kid: kid.errors) kids;
      })
        (inOrder (b.concatMap (x: x.kids) spawned ++ nested))
    )
      (map (
        spawner:
        (found: {
          errors = found.errors;
          kids = h.mapAttrsToList (
            name: entry:
            buildScope cx scope view spawner.kindKey name (resolveSpawned cx spawner.kindKey name entry)
          ) found.matched;
        })
          (spawner.run scope view)
      ) (b.attrValues cx.spawners.${scope.kindKey}))
      (
        b.concatMap (
          kind:
          if b.isAttrs scope.nestedRaw.${kind} then
            h.mapAttrsToList (
              name: raw:
              (kindKey: buildScope cx scope view kindKey name (evalInstance cx kindKey name (stripSpawnRaw raw)))
                (h.renderKind (scope.kind ++ [ kind ]))
            ) scope.nestedRaw.${kind}
          else
            [ ]
        ) cx.kinds.${scope.kindKey}.childKinds
      );

  # `parentView` is the public record of `parent`; both are null at the root.
  buildScope =
    cx: parent: parentView: kindKey: name: inst:
    (
      kind: id:
      (built: {
        inherit (built) scope;
        descendants = built.kids.scopes;
        order = if inst.order == null then 0 else inst.order;
        errors = inst.errors ++ built.kids.errors;
      })
        (
          h.fix (st: {
            scope = {
              __scope = {
                inherit id name kind;
                path =
                  if parent == null then
                    [ ]
                  else
                    parent.__scope.path
                    ++ [
                      { inherit kind name; }
                    ];
              };
              __instRef = d2.mkInstRef kind name;
              _key = "scope:${id}";
              inherit
                id
                name
                kind
                kindKey
                parent
                ;
              inherit (inst)
                data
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
            kids = expandChildren cx st.scope (viewOf cx.instData st.scope parentView);
          })
        )
    )
      cx.kinds.${kindKey}.path
      (
        if parent == null then
          "root"
        else if parent.parent == null then
          "${kindKey}:${name}"
        else
          "${parent.id}/${kindKey}:${name}"
      );

  # ── Stage 3c: EDB facts for the Datalog solver ──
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

  # One field for the solver, compiled once per kind. `element` is the same field for a list item.
  factField = path: schema: {
    inherit path schema;
    key = h.renderKind path;
    isOpaque = isOpaqueType schema;
    isGroup = b.isAttrs schema && !(t.isType schema);
    element = factField path (if t.isType schema then (t.toType schema).elemType else null);
  };
  subField = field: k: factField (field.path ++ [ k ]) (field.schema.${k} or null);

  fieldAtoms =
    field: node: val:
    if val == null then
      [ ]
    else
      [
        [
          "hasField"
          field.key
          node
        ]
      ]
      ++ (
        if field.isOpaque then
          [ ]
        else if val ? __inst || val ? __scope then
          [
            [
              "ref"
              field.key
              node
              (h.renderKind (val.__inst or val.__scope).kind)
              (val.__inst or val.__scope).name
            ]
          ]
        else if b.isString val || b.isInt val || b.isBool val then
          [
            [
              "val"
              field.key
              node
              val
            ]
          ]
        else if b.isPath val then
          [
            [
              "val"
              field.key
              node
              (toString val)
            ]
          ]
        else if b.isList val then
          h.optional (val != [ ] && !field.element.isOpaque) [
            "val"
            field.key
            node
            (t.jsonSafe val)
          ]
          ++ b.concatMap (fieldAtoms field.element node) val
        else if field.isGroup && h.isPlainAttrs val then
          b.concatLists (h.mapAttrsToList (k: fieldAtoms (subField field k) node) val)
        else
          [ ]
      );

  # A value without a `val` or `ref` fact is opaque: an invariant that reads the field reports it.
  fieldOpaques =
    field: node: val:
    if
      val == null
      ||
        !field.isOpaque
        && (val ? __inst || val ? __scope || b.isString val || b.isInt val || b.isBool val || b.isPath val)
    then
      [ ]
    else if b.isList val && !field.isOpaque then
      b.concatMap (fieldOpaques field.element node) val
    else
      [
        {
          field = field.key;
          inherit node;
        }
      ]
      ++ (
        if !field.isOpaque && field.isGroup && h.isPlainAttrs val then
          b.concatLists (h.mapAttrsToList (k: fieldOpaques (subField field k) node) val)
        else
          [ ]
      );

  # A node is a scope, or a data-only instance that no scope spawns (`yen.gpu.nvidia`).
  nodeOf = cx: id: kindKey: name: data: {
    inherit id kindKey name;
    info = cx.kinds.${kindKey};
    data = cx.kinds.${kindKey}.redact data;
  };
  perField = f: n: b.concatLists (h.mapAttrsToList (k: f n.info.facts.${k} n.id) n.data);

  # The relations of a scope and of a node: `relation -> scope or node -> atoms`.
  scopeRelations = nearestOf: {
    scope = sc: [
      [
        "scope"
        sc.id
      ]
    ];
    instance = sc: [
      [
        "instance"
        sc.id
        sc.kindKey
        sc.name
      ]
    ];
    parent =
      sc:
      h.optional (sc.parent != null) [
        "parent"
        sc.id
        sc.parent.id
      ];
    ancestor =
      sc:
      map (anc: [
        "ancestor"
        sc.id
        anc.id
      ]) (b.tail sc.rup);
    hasChild =
      sc:
      h.optional (sc.children != [ ]) [
        "hasChild"
        sc.id
      ];
    nearest =
      sc:
      h.mapAttrsToList (kKey: id: [
        "nearest"
        kKey
        sc.id
        id
      ]) nearestOf.${sc.id};
  };
  nodeRelations = {
    node = n: [
      [
        "node"
        n.id
      ]
    ];
    nodeOf = n: [
      [
        "nodeOf"
        n.id
        n.kindKey
        n.name
      ]
    ];
    kind =
      n:
      map (superK: [
        "kind"
        superK
        n.id
      ]) n.info.supers;
  };
  nameAtoms = n: [
    [
      "val"
      "name"
      n.id
      n.name
    ]
    [
      "hasField"
      "name"
      n.id
    ]
  ];
  valueAtoms = n: nameAtoms n ++ perField fieldAtoms n;

  factsOf =
    scopeRels: scopes: scopeNodes: dataNodes:
    (nodes: nodeFacts: valued: {
      # The whole set as one list, for `result.facts` and the certificates.
      edbFacts =
        b.concatLists (
          h.zipWith (
            sc: n:
            b.concatLists [
              (scopeRels.scope sc)
              (scopeRels.instance sc)
              (scopeRels.parent sc)
              (scopeRels.ancestor sc)
              (scopeRels.hasChild sc)
              (scopeRels.nearest sc)
              (nodeFacts n)
            ]
          ) scopes scopeNodes
        )
        ++ b.concatMap nodeFacts dataNodes;
      # The same set per relation. A relation that no rule reads is never built.
      edb =
        b.mapAttrs (_: rel: b.concatMap rel scopes) scopeRels
        // b.mapAttrs (_: rel: b.concatMap rel nodes) nodeRelations
        // {
          val = valued.val or [ ];
          ref = valued.ref or [ ];
          hasField = valued.hasField or [ ];
        };
      opaqueFields = b.concatMap (perField fieldOpaques) nodes;
    })
      (scopeNodes ++ dataNodes)
      (
        n:
        b.concatLists [
          (nodeRelations.node n)
          (nodeRelations.nodeOf n)
          (nameAtoms n)
          (nodeRelations.kind n)
          (perField fieldAtoms n)
        ]
      )
      (b.groupBy b.head (b.concatMap valueAtoms (scopeNodes ++ dataNodes)));

  # The static context of one fleet: declarations, instance data, and compiled spawns.
  contextOf =
    decl:
    h.fix (cx: {
      inherit decl;
      inherit (decl) subtypes supertypes;
      kinds = b.mapAttrs (kindInfo decl) decl.kinds;
      spawners = b.mapAttrs (_: kd: b.mapAttrs (spawnerOf cx kd.path) kd.spawns) decl.kinds;
      top = evalTopInstances cx;
      topInsts = cx.top.byKind;
      instData = b.mapAttrs (_: b.mapAttrs (_: inst: inst.data)) cx.top.byKind;
    });

  rootInstance =
    cx:
    if (cx.topInsts.root or { }) != { } then
      b.head (b.attrValues cx.topInsts.root)
    else
      evalInstance cx "root" "root" { };

  byScopeId =
    f: scopes:
    b.listToAttrs (
      map (sc: {
        name = sc.id;
        value = f sc;
      }) scopes
    );

  treeOf =
    cx: root: scopes:
    (
      byInst:
      {
        inherit scopes byInst;
        inherit (cx) instData subtypes supertypes;
        topInstances = cx.topInsts;
        root = root.scope;
        byId = byScopeId (sc: sc) scopes;
        scopeData = byScopeId (sc: sc.data) scopes;
        scopeView = inheritDown scopes (viewOf cx.instData);
        inheritDown = inheritDown scopes;
        treeErrors = cx.top.errors ++ root.errors;
      }
      //
        factsOf
          (scopeRelations (
            inheritDown scopes (
              sc: above:
              (if above == null then { } else above)
              // b.listToAttrs (
                map (name: {
                  inherit name;
                  value = sc.id;
                }) cx.kinds.${sc.kindKey}.supers
              )
            )
          ))
          scopes
          (map (sc: nodeOf cx sc.id sc.kindKey sc.name sc.data) scopes)
          (
            b.concatMap (
              tk:
              h.mapAttrsToList (name: inst: nodeOf cx "inst:${tk}:${name}" tk name inst.data) (
                b.removeAttrs cx.topInsts.${tk} (b.attrNames (byInst.${tk} or { }))
              )
            ) cx.decl.topKindNames
          )
    )
      (b.mapAttrs (_: b.groupBy (sc: sc.name)) (b.groupBy (sc: sc.kindKey) scopes));

  buildTree =
    decl:
    (
      cx:
      (root: treeOf cx root ([ root.scope ] ++ root.descendants)) (
        buildScope cx null null "root" "root" (rootInstance cx)
      )
    )
      (contextOf decl);
in
{
  inherit buildTree;
}
