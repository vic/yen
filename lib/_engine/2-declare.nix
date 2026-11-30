# Stage 2: Declaration trie, uniform kind paths, `extends` inheritance, first-class refs
# (`kind`, `field`, `sink`, `aspect`, `kit`, `assembly`, `relation`, `facts`), and `refEnv`.
self:
let
  b = builtins;
  h = self._core.helpers;
  t = self._core.types;
  r = self._core.reduce;
  s = self._core.select;
  g = self._core.graphs;
  c = self._core.cycle;
  d = self._core.datalog;
  kitsMod = self._engine."2b-kits";
  aspMod = self._engine."2a-aspects";

  reservedTop = [
    "kinds"
    "aspects"
    "kits"
    "assemblies"
    "invariants"
    "relations"
    "helpers"
    "queries"
    "labels"
    "flake"
  ];

  kindKeys = [
    "extends"
    "fields"
    "spawns"
    "sinks"
    "kinds"
    "aspects"
    "use"
    "drop"
    "set"
    "on"
    "wall"
    "passUp"
    "intercept"
  ];

  sinkKeys = [
    "at"
    "of"
    "reduce"
    "raw"
    "allowOrphan"
    "into"
    "intoParent"
  ];

  reservedSourceArgs = [
    "self"
    "scope"
    "sinks"
    "settings"
    "tree"
    "assembly"
    "role"
    "peers"
    "exports"
    "errors"
    "emit"
    "facts"
  ];

  # A top kind lives at `yen.<kind>`, next to the API and the ref sections; a shared name would hide one.
  refEnvNames = b.attrNames self.api ++ [
    "kinds"
    "aspects"
    "kits"
    "assemblies"
    "relations"
    "facts"
    "helpers"
    "labels"
  ];
  refEnvCollisions =
    topKinds:
    map (
      k:
      h.errWith "kind:${k}" "kind `${k}` collides with `yen.${k}`, a name of the Yen API or a ref section"
        {
          code = "name-collision";
          fix = "rename kind `${k}`";
        }
    ) (b.filter (k: b.elem k refEnvNames) topKinds);

  # ── Trie builder with provenance (`declaredIn`) and `two-answers` conflict detection ──
  isOpaqueLeaf =
    v:
    !b.isAttrs v
    || h.isRef v
    || t.isType v
    || (v ? __sel)
    || c.isMiddleware v
    || (v.type or null) == "derivation"
    || (v ? outPath)
    || (v ? stdenv)
    || (v ? legacyPackages)
    || (v ? _type)
    || (v ? __functor)
    || (v ? __yenMany)
    || (v ? __yenLit)
    || (v ? __yenEmit)
    || (v ? __yenBind);

  mergeNodes =
    path: a: cNode:
    if a.isGroup && cNode.isGroup then
      {
        isGroup = true;
        origins = h.uniq (a.origins ++ cNode.origins);
        children =
          a.children
          // b.mapAttrs (
            k: v: if a.children ? ${k} then mergeFlex (path ++ [ k ]) a.children.${k} v else v
          ) cNode.children;
        errors = a.errors ++ cNode.errors;
      }
    else if !a.isGroup && !cNode.isGroup then
      {
        isGroup = false;
        origins = h.uniq (a.origins ++ cNode.origins);
        entries = a.entries ++ cNode.entries;
        errors = a.errors ++ cNode.errors;
      }
    else
      {
        inherit (a) isGroup;
        origins = h.uniq (a.origins ++ cNode.origins);
        children = a.children or { };
        entries = a.entries or [ ];
        errors =
          a.errors
          ++ cNode.errors
          ++ [
            (h.errWith (b.head cNode.origins)
              "incompatible declarations at `${h.renderKind path}` (attrset vs leaf)"
              {
                code = "two-answers";
                inherit path;
                origins = h.uniq (a.origins ++ cNode.origins);
                fix = "ensure every module declares the same shape at `${h.renderKind path}`";
              }
            )
          ];
      };

  mergeFlex =
    path: a: cNode:
    if !a.isGroup && b.all (e: e.value == { }) a.entries && cNode.isGroup then
      cNode
      // {
        origins = h.uniq (a.origins ++ cNode.origins);
        errors = a.errors ++ cNode.errors;
      }
    else if a.isGroup && !cNode.isGroup && b.all (e: e.value == { }) cNode.entries then
      a
      // {
        origins = h.uniq (a.origins ++ cNode.origins);
        errors = a.errors ++ cNode.errors;
      }
    else
      mergeNodes path a cNode;

  toTrieNode =
    origin: idx: path: val:
    if isOpaqueLeaf val || val == { } then
      {
        isGroup = false;
        origins = [ origin ];
        entries = [
          {
            value = val;
            inherit origin idx;
          }
        ];
        errors = [ ];
      }
    else
      {
        isGroup = true;
        origins = [ origin ];
        children = b.mapAttrs (k: v: toTrieNode origin idx (path ++ [ k ]) v) val;
        errors = [ ];
      };

  mergeModuleYen =
    acc: mod:
    if !b.isAttrs mod.yen then
      acc
      // {
        errors = acc.errors ++ [
          (h.errWith mod.origin "`yen` must be an attrset" {
            code = "bad-module";
            path = [ "yen" ];
            fix = "write `yen = { ... };`";
          })
        ];
      }
    else
      mergeFlex [ ] acc (toTrieNode mod.origin mod.idx [ ] mod.yen);

  buildTrie =
    mods:
    b.foldl' mergeModuleYen {
      isGroup = true;
      origins = [ ];
      children = { };
      errors = [ ];
    } mods;

  matLeaf =
    path: entries:
    (
      nonEmpty:
      if nonEmpty == [ ] then
        {
          value = { };
          errors = [ ];
        }
      else if b.length nonEmpty == 1 || b.all (e: h.same e.value (b.head nonEmpty).value) nonEmpty then
        {
          inherit (b.head nonEmpty) value;
          errors = [ ];
        }
      else
        {
          inherit (b.head nonEmpty) value;
          errors = [
            (h.errWith (b.elemAt nonEmpty 1).origin "conflicting declarations at `yen.${h.renderKind path}`" {
              code = "two-answers";
              inherit path;
              origins = h.uniq (map (e: e.origin) nonEmpty);
              fix = "keep one value at `yen.${h.renderKind path}`, or use a sink with a reducer";
            })
          ];
        }
    )
      (b.filter (e: e.value != { } || b.length entries == 1) entries);

  matNode =
    path: node:
    if !node.isGroup then
      matLeaf path node.entries
    else
      b.foldl'
        (
          acc: k:
          (sub: {
            value = acc.value // {
              ${k} = sub.value;
            };
            errors = acc.errors ++ sub.errors;
          })
            (matNode (path ++ [ k ]) node.children.${k})
        )
        {
          value = { };
          inherit (node) errors;
        }
        (h.names node.children);

  trieAt =
    path: node:
    b.foldl' (
      cur: k: if cur != null && cur.isGroup && cur.children ? ${k} then cur.children.${k} else null
    ) node path;

  collectDeclaredIn =
    path: node:
    {
      ${h.renderKind path} = node.origins;
    }
    // (
      if node.isGroup then
        h.concatMapAttrs (k: sub: collectDeclaredIn (path ++ [ k ]) sub) node.children
      else
        { }
    );

  # ── Shallow lazy discovery for `refEnv` (NEVER forces RHS thunks -> zero cycles!) ──
  shallowTopKeys =
    mods: h.uniq (b.concatMap (m: if b.isAttrs m.yen then h.names m.yen else [ ]) mods);

  shallowSectionKeys =
    mods: sec:
    h.uniq (
      b.concatMap (m: if b.isAttrs (m.yen.${sec} or null) then h.names m.yen.${sec} else [ ]) mods
    );

  shallowKindTree =
    mods: path:
    (ks: h.genAttrs ks (k: shallowKindTree mods (path ++ [ k ]))) (
      h.uniq (
        b.concatMap (
          m:
          (node: if b.isAttrs node && b.isAttrs (node.kinds or null) then h.names node.kinds else [ ]) (
            h.getAt (b.concatMap (seg: [
              "kinds"
              seg
            ]) path) m.yen
          )
        ) mods
      )
    );

  shallowSinksUnder =
    node:
    if !b.isAttrs node then
      [ ]
    else
      (if b.isAttrs (node.sinks or null) then h.names node.sinks else [ ])
      ++ (
        if b.isAttrs (node.kinds or null) then
          b.concatLists (h.mapAttrsToList (_: shallowSinksUnder) node.kinds)
        else
          [ ]
      );

  shallowSinkNamesOf =
    mods:
    h.uniq (
      [ "out" ]
      ++ b.concatMap (
        m:
        if b.isAttrs (m.yen.kinds or null) then
          b.concatLists (h.mapAttrsToList (_: shallowSinksUnder) m.yen.kinds)
        else
          [ ]
      ) mods
    );

  # ── Kind flattening and `extends` inheritance ──
  flattenKindsAt =
    prefix: kindMap:
    h.concatMapAttrs (
      k: decl:
      (
        path:
        (
          kKey:
          {
            ${kKey} = {
              inherit path;
              key = kKey;
              raw = if b.isAttrs decl then decl else { };
              badDecl = !b.isAttrs decl;
            };
          }
          // (
            if b.isAttrs decl && b.isAttrs (decl.kinds or null) then flattenKindsAt path decl.kinds else { }
          )
        )
          (h.renderKind path)
      )
        (prefix ++ [ k ])
    ) kindMap;

  directSupers =
    raw: map (x: h.renderKind x.__kind) (b.filter h.isKindRef (h.toList (raw.extends or [ ])));

  extendsErrsFor =
    kKey: raw:
    map (
      _:
      h.errWith "kind:${kKey}" "`extends` expects a `yen.kinds.<name>` reference" {
        code = "bad-extends";
        path = [
          "kinds"
          kKey
          "extends"
        ];
        fix = "pass `yen.kinds.<superKind>` (or a list of kind refs)";
      }
    ) (b.filter (x: !(h.isKindRef x)) (h.toList (raw.extends or [ ])));

  foldSupers =
    acc: supers: field: init: fn:
    b.foldl' (a: sk: fn a (acc.${sk}.${field} or init)) init supers;

  mergeOnSpec =
    a: cSpec:
    if b.isList cSpec then
      cSpec
    else if b.isAttrs a && b.isAttrs cSpec then
      a // cSpec
    else if b.isAttrs cSpec then
      cSpec
    else
      a;

  rootDefaultOut = {
    out = {
      reduce = r.merge;
      allowOrphan = true;
    };
  };

  mergeSinkMaps =
    a: c:
    a
    // b.mapAttrs (
      sn: sDecl:
      if a ? ${sn} && b.isAttrs a.${sn} && b.isAttrs sDecl then h.recursiveMerge a.${sn} sDecl else sDecl
    ) c;

  buildInheritedKind =
    acc: flat: kKey:
    (
      raw:
      (
        supers:
        (baseSinks: {
          inherit (flat.${kKey}) path key;
          inherit supers;
          fields = h.recursiveMerge (foldSupers acc supers "fields" { } h.recursiveMerge) (raw.fields or { });
          spawns = (foldSupers acc supers "spawns" { } (a: x: a // x)) // (raw.spawns or { });
          sinks =
            (if kKey == "root" then rootDefaultOut else { })
            // baseSinks
            // (
              if kKey == "root" && baseSinks ? out then
                { out = h.recursiveMerge rootDefaultOut.out baseSinks.out; }
              else
                { }
            );
          use = (foldSupers acc supers "use" [ ] (a: x: a ++ x)) ++ h.toList (raw.use or [ ]);
          drop = (foldSupers acc supers "drop" [ ] (a: x: a ++ x)) ++ h.toList (raw.drop or [ ]);
          set = (foldSupers acc supers "set" [ ] (a: x: a ++ x)) ++ h.toList (raw.set or [ ]);
          wall = (raw.wall or false) || b.any (sk: acc.${sk}.wall or false) supers;
          passUp = (foldSupers acc supers "passUp" [ ] (a: x: a ++ x)) ++ h.toList (raw.passUp or [ ]);
          intercept =
            (foldSupers acc supers "intercept" [ ] (a: x: a ++ x)) ++ h.toList (raw.intercept or [ ]);
          on = mergeOnSpec (foldSupers acc supers "on" { } mergeOnSpec) (raw.on or { });
          aspects = raw.aspects or { };
          childKinds = if b.isAttrs (raw.kinds or null) then h.names raw.kinds else [ ];
        })
          (mergeSinkMaps (foldSupers acc supers "sinks" { } mergeSinkMaps) (raw.sinks or { }))
      )
        (directSupers raw)
    )
      flat.${kKey}.raw;

  resolveKindsInheritance =
    flat:
    (
      depG:
      (
        cycs:
        (
          ord:
          (
            kinds:
            (subtypes: supertypes: {
              inherit kinds subtypes supertypes;
              errors =
                map (
                  cy:
                  h.errWith "kinds" "cyclic `extends` inheritance: ${b.concatStringsSep " -> " cy}" {
                    code = "extends-cycle";
                    cycle = cy;
                    fix = "break the `extends` cycle between kinds";
                  }
                ) cycs
                ++ b.concatLists (h.mapAttrsToList (k: d: extendsErrsFor k d.raw) flat);
            })
              (h.genAttrs (h.names kinds) (
                superK: b.filter (subK: b.elem superK (g.reachFrom depG subK)) (h.names kinds)
              ))
              (h.genAttrs (h.names kinds) (subK: g.reachFrom depG subK))
          )
            (
              b.foldl' (
                acc: kKey: if flat ? ${kKey} then acc // { ${kKey} = buildInheritedKind acc flat kKey; } else acc
              ) { } ord
            )
        )
          (h.reverse (g.topo depG))
      )
        (g.cycles depG)
    )
      (b.mapAttrs (_: d: directSupers d.raw) flat);

  # ── First-class Field, Sink, Kind, Instance, Relation, and Facts refs ──
  mkFieldRefs =
    kindPath: fPath: schemaNode:
    if !b.isAttrs schemaNode || t.isType schemaNode || h.isRef schemaNode then
      {
        __field = {
          kind = kindPath;
          path = fPath;
        };
        _key = "field:${h.renderKind kindPath}:${h.renderKind fPath}";
      }
    else
      {
        __field = {
          kind = kindPath;
          path = fPath;
        };
        _key = "field:${h.renderKind kindPath}:${h.renderKind fPath}";
      }
      // b.mapAttrs (k: v: mkFieldRefs kindPath (fPath ++ [ k ]) v) schemaNode;

  mkSinkRef = kindPath: sinkName: {
    __sink = {
      kind = kindPath;
      name = sinkName;
    };
    _key = "sink:${h.renderKind kindPath}:${sinkName}";
    name = sinkName;
  };

  mkKindRef =
    kinds: kindPath: childNames:
    (
      kKey:
      s.attachMethods (
        {
          __kind = kindPath;
          _key = "kind:${kKey}";
          fields = b.mapAttrs (f: v: mkFieldRefs kindPath [ f ] v) (kinds.${kKey}.fields or { });
          sinks = b.mapAttrs (sn: _: mkSinkRef kindPath sn) (kinds.${kKey}.sinks or { });
        }
        // h.genAttrs childNames (
          cn:
          mkKindRef kinds (kindPath ++ [ cn ]) (kinds.${h.renderKind (kindPath ++ [ cn ])}.childKinds or [ ])
        )
      )
    )
      (h.renderKind kindPath);

  mkInstRef =
    kindPath: instName:
    s.attachMethods {
      __inst = {
        kind = kindPath;
        name = instName;
      };
      _key = "inst:${h.renderKind kindPath}:${instName}";
      kind = kindPath;
      name = instName;
    };

  # Zero-boilerplate curried Relation Ref: works for ANY arity (`reaches A B`, `reaches S yen.node.c`, or `at = exposed`!).
  mkRelRef = name: {
    __rel = "rel:${name}";
    __arity = 0;
    atom = [ "rel:${name}" ];
    join = [ ];
    __functor =
      selfRel: arg:
      if h.isInstRef arg then
        (
          jv:
          selfRel
          // {
            atom = selfRel.atom ++ [ jv ];
            join = selfRel.join ++ [
              [
                "nodeOf"
                jv
                (h.renderKind arg.__inst.kind)
                arg.__inst.name
              ]
            ];
            __arity = selfRel.__arity + 1;
          }
        )
          { var = "#r${toString selfRel.__arity}_"; }
      else
        selfRel
        // {
          atom = selfRel.atom ++ [ arg ];
          __arity = selfRel.__arity + 1;
        };
  };

  # Ref-typed `yen.facts` Datalog literal builders (zero string tags!).
  lit = atom: {
    inherit atom;
    join = [ ];
  };

  isRefFieldType =
    ty:
    t.isType ty
    && (
      (t.toType ty).kindRef != null
      || ((t.toType ty).outerKind or null) == "listOf" && ((t.toType ty).elemType.kindRef or null) != null
      || ((t.toType ty).outerKind or null) == "maybe" && isRefFieldType (t.toType ty).elemType
    );

  mkFieldFact =
    fPath: ty:
    (fKey: isRefF: {
      __functor =
        _: sArg: valArg:
        if !isRefF then
          lit [
            "val"
            fKey
            sArg
            valArg
          ]
        else if h.isInstRef valArg then
          lit [
            "ref"
            fKey
            sArg
            (h.renderKind valArg.__inst.kind)
            valArg.__inst.name
          ]
        else
          {
            atom = [
              "ref"
              fKey
              sArg
              { var = "#k"; }
              { var = "#n"; }
            ];
            join = [
              [
                "nodeOf"
                valArg
                { var = "#k"; }
                { var = "#n"; }
              ]
            ];
          };
      set =
        sArg:
        lit [
          "hasField"
          fKey
          sArg
        ];
    })
      (h.renderKind fPath)
      (isRefFieldType ty);

  mkFactsForKind =
    fields:
    b.mapAttrs (
      f: v:
      if t.isType v || !h.isPlainAttrs v then
        mkFieldFact [ f ] v
      else
        b.mapAttrs (sub: sv: mkFieldFact [ f sub ] sv) v
    ) fields;

  hasTargetKey =
    a:
    if h.isAspectRef a then
      "aspect:${h.renderKind a.__aspect.path}"
    else if h.isKitRoleRef a then
      "krole:${a.__kitRole.kit}:${a.__kitRole.role}"
    else if h.isAssemblyRoleRef a then
      "arole:${a.__assemblyRole.assembly}:${a.__assemblyRole.role}"
    else
      h.refKey a;

  mkFacts =
    kinds:
    {
      scope =
        sArg:
        lit [
          "scope"
          sArg
        ];
      kind =
        kRef: sArg:
        lit [
          "kind"
          (h.renderKind kRef.__kind)
          sArg
        ];
      instance =
        sArg: instRef:
        lit [
          "nodeOf"
          sArg
          (h.renderKind instRef.__inst.kind)
          instRef.__inst.name
        ];
      parent =
        child: par:
        lit [
          "parent"
          child
          par
        ];
      ancestor =
        desc: anc:
        lit [
          "ancestor"
          desc
          anc
        ];
      nearest =
        kRef: sArg: anc:
        lit [
          "nearest"
          (h.renderKind kRef.__kind)
          sArg
          anc
        ];
      has =
        target: sArg:
        lit [
          "has"
          (hasTargetKey target)
          sArg
        ];
      edge =
        sinkRef: from: to:
        lit [
          "edge"
          sinkRef.__sink.name
          from
          to
        ];
      error =
        code: from:
        lit [
          "error"
          code
          from
        ];
      inherit (d)
        count
        sum
        min
        max
        ;
    }
    // b.mapAttrs (
      cmpName: _: x: y:
      lit [
        cmpName
        x
        y
      ]
    ) (b.removeAttrs d.comparisons [ "nonEmpty" ])
    // {
      nonEmpty =
        x:
        lit [
          "nonEmpty"
          x
        ];
    }
    // b.mapAttrs (_: kDecl: mkFactsForKind (kDecl.fields or { })) kinds;

  # ── Validation of kinds, sinks, collisions, and top-level keys ──
  validateSink =
    kinds: kKey: sn: sDecl:
    if !b.isAttrs sDecl then
      [
        (h.errWith "kind:${kKey}.sinks.${sn}" "sink `${sn}` must be an attrset" {
          code = "bad-sink";
          fix = "declare `sinks.${sn} = { reduce = ...; };`";
        })
      ]
    else
      map (k: h.unknown "kind:${kKey}.sinks.${sn}" [ "kinds" kKey "sinks" sn k ] k sinkKeys) (
        b.filter (k: !(b.elem k sinkKeys)) (h.names sDecl)
      )
      ++ (if sDecl ? at then s.validate kinds "kind:${kKey}.sinks.${sn}" kKey sDecl.at else [ ]);

  validateKind =
    kinds: kKey: raw:
    map (k: h.unknown "kind:${kKey}" [ "kinds" kKey k ] k kindKeys) (
      b.filter (k: !(b.elem k kindKeys)) (h.names raw)
    )
    ++ b.concatLists (h.mapAttrsToList (validateSink kinds kKey) (raw.sinks or { }))
    # a wrong `intercept` or `passUp` fails here: at a kind boundary nothing else would report it
    ++
      map (e: e // { from = "kind:${kKey}"; })
        (self._core.cycle.compose (
          h.toList (raw.intercept or [ ]) ++ [ (self._core.cycle.wall (raw.passUp or [ ])) ]
        )).errors;

  collisionErrors =
    kinds: allSinkNames:
    (
      kindLeaves:
      b.concatMap (
        sn:
        h.optional (b.elem sn kindLeaves || b.elem sn reservedSourceArgs) (
          h.errWith "sink:${sn}" "sink name `${sn}` collides with a kind name or reserved source arg" {
            code = "name-collision";
            sink = sn;
            fix = "rename sink `${sn}` so it does not collide with a kind leaf or reserved arg";
          }
        )
      ) allSinkNames
    )
      (h.uniq (map (k: b.elemAt kinds.${k}.path (b.length kinds.${k}.path - 1)) (h.names kinds)));

  mkInstRefWith =
    data: kindPath: instName:
    s.attachMethods (
      data
      // {
        __inst = {
          kind = kindPath;
          name = instName;
        };
        _key = "inst:${h.renderKind kindPath}:${instName}";
        kind = kindPath;
        name = instName;
      }
    );

  # ── Build lazy `refEnv` purely from shallow module shapes (ZERO trie forcing -> ZERO cycles!) ──
  buildRefEnv =
    mods: decl: instData:
    (
      topKinds: shallowSinks:
      (
        kRefs:
        self.api
        // {
          kinds = kRefs;
          inherit (kRefs) root;
          aspects = aspMod.shallowAspectTreeAt shallowSinks mods [ ];
          kits = h.genAttrs (shallowSectionKeys mods "kits") (
            kn:
            kitsMod.mkKitRef kn (
              h.uniq (
                b.concatMap (
                  m: if b.isAttrs (m.yen.kits.${kn}.roles or null) then h.names m.yen.kits.${kn}.roles else [ ]
                ) mods
              )
            )
          );
          assemblies = h.genAttrs (shallowSectionKeys mods "assemblies") (
            an: decl.assemblies.${an}.ref or (kitsMod.mkAsmRef an "" [ ])
          );
          relations = h.genAttrs (shallowSectionKeys mods "relations") mkRelRef;
          facts = mkFacts decl.kinds;
          inherit (decl) helpers;
          inherit (decl) labels;
        }
        // h.genAttrs (b.filter (tk: tk != "root") topKinds) (
          tk: h.genAttrs (shallowSectionKeys mods tk) (n: mkInstRefWith (instData.${tk}.${n} or { }) [ tk ] n)
        )
      )
        (h.genAttrs topKinds (tk: mkKindRef decl.kinds [ tk ] (h.names (shallowKindTree mods [ tk ]))))
    )
      (h.uniq ([ "root" ] ++ shallowSectionKeys mods "kinds"))
      (shallowSinkNamesOf mods);

  # ── Build complete Stage 2 declarations ──
  declare =
    mods:
    (
      trie:
      (
        rawKindsMat:
        (
          rawKindsMap:
          (
            flatKinds:
            (
              inh:
              (
                kinds:
                (
                  allSinkNames:
                  (
                    aspectsRes:
                    (
                      kitsMat:
                      (
                        rawKits:
                        (
                          asmsMat:
                          (
                            asmExpanded:
                            (
                              helpersMat:
                              (
                                relsMat:
                                (
                                  invsMat:
                                  (
                                    queriesMat:
                                    (
                                      labelsMat:
                                      (
                                        flakeMat:
                                        (
                                          topKindNames:
                                          (
                                            unknownTopErrs:
                                            (kindValErrs: {
                                              inherit
                                                trie
                                                kinds
                                                allSinkNames
                                                topKindNames
                                                ;
                                              inherit (inh) subtypes supertypes;
                                              inherit (aspectsRes) aspects;
                                              kits = rawKits;
                                              inherit (asmExpanded) assemblies;
                                              helpers = helpersMat.value;
                                              relations = relsMat.value;
                                              invariants = invsMat.value;
                                              queries = queriesMat.value;
                                              labels = labelsMat.value;
                                              flake = if trieAt [ "flake" ] trie == null then null else flakeMat.value;
                                              declaredIn = collectDeclaredIn [ ] trie;
                                              declErrors =
                                                trie.errors
                                                ++ rawKindsMat.errors
                                                ++ inh.errors
                                                ++ unknownTopErrs
                                                ++ kindValErrs
                                                ++ collisionErrors kinds allSinkNames
                                                ++ refEnvCollisions topKindNames
                                                ++ aspectsRes.errors
                                                ++ kitsMat.errors
                                                ++ asmsMat.errors
                                                ++ asmExpanded.errors
                                                ++ helpersMat.errors
                                                ++ labelsMat.errors
                                                ++ flakeMat.errors;
                                            })
                                              (b.concatLists (h.mapAttrsToList (k: d: validateKind kinds k d.raw) flatKinds))
                                          )
                                            (
                                              map (k: h.unknown "yen" [ "yen" k ] k (reservedTop ++ topKindNames)) (
                                                b.filter (k: !(b.elem k reservedTop) && !(b.elem k topKindNames)) (shallowTopKeys mods)
                                              )
                                            )
                                        )
                                          (h.uniq ([ "root" ] ++ shallowSectionKeys mods "kinds"))
                                      )
                                        (
                                          if trieAt [ "flake" ] trie == null then
                                            {
                                              value = null;
                                              errors = [ ];
                                            }
                                          else
                                            matNode [ "flake" ] (trieAt [ "flake" ] trie)
                                        )
                                    )
                                      (
                                        if trieAt [ "labels" ] trie == null then
                                          {
                                            value = { };
                                            errors = [ ];
                                          }
                                        else
                                          matNode [ "labels" ] (trieAt [ "labels" ] trie)
                                      )
                                  )
                                    (
                                      if trieAt [ "queries" ] trie == null then
                                        {
                                          value = { };
                                          errors = [ ];
                                        }
                                      else
                                        matNode [ "queries" ] (trieAt [ "queries" ] trie)
                                    )
                                )
                                  (
                                    if trieAt [ "invariants" ] trie == null then
                                      {
                                        value = { };
                                        errors = [ ];
                                      }
                                    else
                                      matNode [ "invariants" ] (trieAt [ "invariants" ] trie)
                                  )
                              )
                                (
                                  if trieAt [ "relations" ] trie == null then
                                    {
                                      value = { };
                                      errors = [ ];
                                    }
                                  else
                                    matNode [ "relations" ] (trieAt [ "relations" ] trie)
                                )
                            )
                              (
                                if trieAt [ "helpers" ] trie == null then
                                  {
                                    value = { };
                                    errors = [ ];
                                  }
                                else
                                  matNode [ "helpers" ] (trieAt [ "helpers" ] trie)
                              )
                          )
                            (
                              kitsMod.expandAll {
                                inherit kinds;
                                inherit (inh) subtypes;
                                kits = rawKits;
                              } asmsMat.value
                            )
                        )
                          (
                            if trieAt [ "assemblies" ] trie == null then
                              {
                                value = { };
                                errors = [ ];
                              }
                            else
                              matNode [ "assemblies" ] (trieAt [ "assemblies" ] trie)
                          )
                      )
                        (if b.isAttrs kitsMat.value then kitsMat.value else { })
                    )
                      (
                        if trieAt [ "kits" ] trie == null then
                          {
                            value = { };
                            errors = [ ];
                          }
                        else
                          matNode [ "kits" ] (trieAt [ "kits" ] trie)
                      )
                  )
                    (aspMod.extractAspects mods kinds allSinkNames)
                )
                  (h.uniq (b.concatLists (h.mapAttrsToList (_: kd: h.names kd.sinks) kinds)))
              )
                inh.kinds
            )
              (resolveKindsInheritance flatKinds)
          )
            (flattenKindsAt [ ] rawKindsMap)
        )
          ({ root = { }; } // (if b.isAttrs rawKindsMat.value then rawKindsMat.value else { }))
      )
        (
          if trieAt [ "kinds" ] trie == null then
            {
              value = { };
              errors = [ ];
            }
          else
            matNode [ "kinds" ] (trieAt [ "kinds" ] trie)
        )
    )
      (buildTrie mods);
in
{
  inherit
    reservedTop
    kindKeys
    sinkKeys
    reservedSourceArgs
    buildTrie
    matNode
    trieAt
    mkKindRef
    mkInstRef
    mkFieldRefs
    mkSinkRef
    mkRelRef
    hasTargetKey
    buildRefEnv
    declare
    ;
}
