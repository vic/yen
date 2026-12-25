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
  dp = self._core.datalog_plan;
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
    "parent"
    "scope"
    "sinks"
    "settings"
    "slots"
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

  attrsOr = x: if b.isAttrs x then x else { };

  # ── Trie builder with provenance (`declaredIn`) and `two-answers` conflict detection ──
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
    if h.isOpaqueLeaf val || val == { } then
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
    if node.isGroup then
      h.joinResults node.errors (b.mapAttrs (k: matNode (path ++ [ k ])) node.children)
    else
      matLeaf path node.entries;

  trieAt =
    path: node:
    b.foldl' (
      cur: k: if cur != null && cur.isGroup && cur.children ? ${k} then cur.children.${k} else null
    ) node path;

  # ── Section values, merged straight from the modules ──
  # `defs`: { origin; idx; value; } of each module that declares one path, in load order.
  # One definition stands as it is. Groups merge per key, so only a key declared twice costs more.
  # The trie decides every other mix, with its `two-answers` errors.
  mergeDefs =
    path: defs:
    if b.length defs == 1 then
      {
        inherit (b.head defs) value;
        errors = [ ];
      }
    else if b.any (def: h.isOpaqueLeaf def.value || def.value == { }) defs then
      matNode path (
        b.foldl' (mergeFlex path) (trieOfDef path (b.head defs)) (map (trieOfDef path) (b.tail defs))
      )
    else if b.length defs == 2 then
      (
        a: c:
        (twice: {
          value = a.value // c.value // b.mapAttrs (_: x: x.value) twice;
          errors = b.concatMap (x: x.errors) (b.attrValues twice);
        })
          (
            b.mapAttrs (
              k: _:
              mergeDefs (path ++ [ k ]) [
                (a // { value = a.value.${k}; })
                (c // { value = c.value.${k}; })
              ]
            ) (b.intersectAttrs a.value c.value)
          )
      )
        (b.head defs)
        (b.elemAt defs 1)
    else
      (
        grouped:
        (resolved: {
          value = b.mapAttrs (_: x: x.value) resolved;
          errors = b.concatMap (x: x.errors) (b.attrValues resolved);
        })
          (
            b.mapAttrs (
              k: vs:
              if b.length vs == 1 then
                {
                  value = (b.head vs).value;
                  errors = [ ];
                }
              else
                mergeDefs (path ++ [ k ]) vs
            ) grouped
          )
      )
        (
          b.zipAttrsWith (_: vs: vs) (
            map (def: b.mapAttrs (_: value: def // { inherit value; }) def.value) defs
          )
        );
  trieOfDef = path: def: toTrieNode def.origin def.idx path def.value;

  # Section name -> its definitions. Reads only the keys of `yen`, never a value.
  defsOf =
    mods:
    b.zipAttrsWith (_: defs: defs) (
      map (
        m:
        if b.isAttrs m.yen then
          b.mapAttrs (_: value: {
            inherit (m) origin idx;
            inherit value;
          }) m.yen
        else
          { }
      ) mods
    );

  # The value of one section, or `absent` when no module declares it.
  sectionOf =
    defs: sec: absent:
    if defs ? ${sec} then
      mergeDefs [ sec ] defs.${sec}
    else
      {
        value = absent;
        errors = [ ];
      };

  # The last entry wins when two paths render the same, so the entries are in reverse.
  declaredEntries =
    path: node:
    b.concatLists (
      h.reverse (h.mapAttrsToList (k: declaredEntries (path ++ [ k ])) (node.children or { }))
    )
    ++ [
      {
        name = h.renderKind path;
        value = node.origins;
      }
    ];

  # ── Shallow lazy discovery for `refEnv` (NEVER forces RHS thunks -> zero cycles!) ──
  attrsOnly = b.filter b.isAttrs;
  sectionTrees = defs: sec: attrsOnly (map (def: def.value) (defs.${sec} or [ ]));
  shallowSectionKeys = defs: sec: h.namesIn (sectionTrees defs sec);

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
    kindTrees:
    h.uniqStrings (
      [ "out" ]
      ++ b.concatMap (tree: b.concatLists (h.mapAttrsToList (_: shallowSinksUnder) tree)) kindTrees
    );

  # ── Kind flattening and `extends` inheritance ──
  flattenKindsAt =
    prefix: kindMap:
    (
      base: nested:
      if nested == [ ] then
        base
      else
        b.foldl' (acc: k: acc // flattenKindsAt (prefix ++ [ k ]) kindMap.${k}.kinds) base nested
    )
      (b.listToAttrs (
        h.mapAttrsToList (
          k: decl:
          (
            path:
            (key: {
              name = key;
              value = {
                inherit path key;
                raw = attrsOr decl;
                badDecl = !b.isAttrs decl;
              };
            })
              (if prefix == [ ] then k else h.renderKind path)
          )
            (prefix ++ [ k ])
        ) kindMap
      ))
      (b.filter (k: b.isAttrs (kindMap.${k}.kinds or null)) (b.attrNames kindMap));

  directSupers =
    raw:
    if raw ? extends then
      map (x: h.renderKind x.__kind) (b.filter h.isKindRef (h.toList raw.extends))
    else
      [ ];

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
    ) (if raw ? extends then b.filter (x: !(h.isKindRef x)) (h.toList raw.extends) else [ ]);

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
      declaredOn = "root";
    };
  };

  mergeSinkMaps =
    a: c:
    a
    // c
    // b.mapAttrs (
      sn: sDecl: if b.isAttrs a.${sn} && b.isAttrs sDecl then h.recursiveMerge a.${sn} sDecl else sDecl
    ) (b.intersectAttrs a c);

  # What a kind takes from its supertypes, before its own declaration.
  noKind = {
    fields = { };
    spawns = { };
    sinks = { };
    use = [ ];
    drop = [ ];
    set = [ ];
    intercept = [ ];
    on = { };
  };
  joinKinds = a: c: {
    fields = h.recursiveMerge a.fields c.fields;
    spawns = a.spawns // c.spawns;
    sinks = mergeSinkMaps a.sinks c.sinks;
    use = a.use ++ c.use;
    drop = a.drop ++ c.drop;
    set = a.set ++ c.set;
    intercept = a.intercept ++ c.intercept;
    on = mergeOnSpec a.on c.on;
  };

  buildKind =
    supers: above: flat:
    (
      joined:
      joined
      // {
        inherit (flat) path key;
        inherit supers;
        aspects = flat.raw.aspects or { };
        childKinds = if b.isAttrs (flat.raw.kinds or null) then b.attrNames flat.raw.kinds else [ ];
      }
      // (
        if flat.key != "root" then
          { }
        else
          {
            sinks =
              rootDefaultOut
              // joined.sinks
              // (
                if joined.sinks ? out then { out = h.recursiveMerge rootDefaultOut.out joined.sinks.out; } else { }
              );
          }
      )
    )
      (
        joinKinds above {
          fields = flat.raw.fields or { };
          spawns = flat.raw.spawns or { };
          sinks = b.mapAttrs (
            sn: sDecl:
            if b.isAttrs sDecl && !(above.sinks ? ${sn}) then sDecl // { declaredOn = flat.key; } else sDecl
          ) (flat.raw.sinks or { });
          use = h.toList (flat.raw.use or [ ]);
          drop = h.toList (flat.raw.drop or [ ]);
          set = h.toList (flat.raw.set or [ ]);
          intercept = h.toList (flat.raw.intercept or [ ]);
          on = flat.raw.on or { };
        }
      );

  # Supertypes first. In a cycle a supertype that comes later adds nothing.
  buildKinds =
    flat: extending: order:
    (
      base:
      base
      // b.foldl' (
        acc: kKey:
        acc
        // {
          ${kKey} = buildKind extending.${kKey} (b.foldl' joinKinds noKind (
            map (super: acc.${super} or base.${super} or noKind) extending.${kKey}
          )) flat.${kKey};
        }
      ) { } order
    )
      (b.mapAttrs (_: buildKind [ ] noKind) (b.removeAttrs flat (b.attrNames extending)));

  resolveKindsInheritance =
    flat:
    (
      depG:
      (
        extending:
        (walk: subsOf: {
          kinds = buildKinds flat extending (b.filter (kKey: extending ? ${kKey}) (h.reverse walk.order));
          supertypes = b.mapAttrs (
            kKey: _: if extending ? ${kKey} then g.reachFrom depG kKey else [ kKey ]
          ) flat;
          # a kind is its own subtype
          subtypes = b.mapAttrs (
            kKey: _: if subsOf ? ${kKey} then b.sort b.lessThan ([ kKey ] ++ subsOf.${kKey}) else [ kKey ]
          ) flat;
          errors =
            map (
              cy:
              h.errWith "kinds" "cyclic `extends` inheritance: ${b.concatStringsSep " -> " cy}" {
                code = "extends-cycle";
                cycle = cy;
                fix = "break the `extends` cycle between kinds";
              }
            ) walk.cycles
            ++ b.concatLists (h.mapAttrsToList (k: d: extendsErrsFor k d.raw) flat);
        })
          (g.analyze extending)
          (
            b.mapAttrs (_: map (x: x.sub)) (
              b.groupBy (x: x.super) (
                b.concatMap (
                  sub: map (super: { inherit sub super; }) (b.filter (super: super != sub) (g.reachFrom depG sub))
                ) (b.attrNames extending)
              )
            )
          )
      )
        (b.removeAttrs depG (b.filter (kKey: depG.${kKey} == [ ]) (b.attrNames depG)))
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
    if dp.isVar a then
      a
    else if h.isAspectRef a then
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
  validateForwardEntry =
    kinds: kKey: sn: fwdKind: targetSink: spec:
    if !(spec ? at || spec ? wrap) then
      [ ]
    else if spec ? at && !(spec ? emit) && s.isSelector spec.at then
      [
        (h.errWith "kind:${kKey}.sinks.${sn}" "`${fwdKind}.${targetSink}` has `at` without `emit`" {
          code = "bad-sink-forward";
          fix = "add `emit = ...;` alongside `at` inside `${fwdKind}.${targetSink}`";
        })
      ]
    else if h.isForwardSpec spec then
      (
        if spec ? at then
          if !(s.isSelector spec.at) then
            [
              (h.errWith "kind:${kKey}.sinks.${sn}" "`${fwdKind}.${targetSink}.at` must be a selector" {
                code = "not-selector";
                got = b.typeOf spec.at;
                fix = "pass a selector such as `yen.kinds.<k>.where { ... }`";
              })
            ]
          else
            s.validate kinds "kind:${kKey}.sinks.${sn}" kKey spec.at
        else
          [ ]
      )
      ++ (
        if spec ? wrap then
          map (e: e // { from = "sink:${kKey}.${sn}"; }) (c.compose (h.toList spec.wrap)).errors
        else
          [ ]
      )
    else
      [ ];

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
        b.attrNames (b.removeAttrs sDecl sinkKeys)
      )
      ++ (if sDecl ? at then s.validate kinds "kind:${kKey}.sinks.${sn}" kKey sDecl.at else [ ])
      ++ b.concatLists (
        h.mapAttrsToList (validateForwardEntry kinds kKey sn "into") (
          if b.isAttrs (sDecl.into or null) then sDecl.into else { }
        )
      )
      ++ b.concatLists (
        h.mapAttrsToList (validateForwardEntry kinds kKey sn "intoParent") (
          if b.isAttrs (sDecl.intoParent or null) then sDecl.intoParent else { }
        )
      );

  validateKind =
    kinds: kKey: raw:
    map (
      k:
      (
        err:
        if k == "wall" || k == "passUp" then
          err
          // {
            fix = "use `intercept = [ (yen.cycle.wall [ ... ]) ]` or `(yen.cycle.block [ ... ])` instead of `wall`/`passUp`";
          }
        else
          err
      )
        (h.unknown "kind:${kKey}" [ "kinds" kKey k ] k kindKeys)
    ) (b.attrNames (b.removeAttrs raw kindKeys))
    ++ b.concatLists (h.mapAttrsToList (validateSink kinds kKey) (raw.sinks or { }))
    # a wrong `intercept` fails here: at a kind boundary nothing else would report it
    ++
      map (e: e // { from = "kind:${kKey}"; })
        (self._core.cycle.compose (h.toList (raw.intercept or [ ]))).errors;

  collisionErrors =
    kinds: allSinkNames:
    (
      kindLeaves:
      map (
        sn:
        h.errWith "sink:${sn}" "sink name `${sn}` collides with a kind name or reserved source arg" {
          code = "name-collision";
          sink = sn;
          fix = "rename sink `${sn}` so it does not collide with a kind leaf or reserved arg";
        }
      ) (b.filter (sn: b.elem sn kindLeaves || b.elem sn reservedSourceArgs) allSinkNames)
    )
      (map (kd: b.elemAt kd.path (b.length kd.path - 1)) (b.attrValues kinds));

  # ── Shallow kit ref builder & kit-level kind/aspect/relation/invariant extractors ──
  shallowKitPrivateSinks =
    kitFrags:
    b.foldl' (
      acc: f:
      if b.isAttrs (f.private.sinks or null) then
        b.foldl' (
          a2: ownerKind:
          if b.isAttrs (f.private.sinks.${ownerKind} or null) then
            a2 // h.genAttrs (h.names f.private.sinks.${ownerKind}) (_: ownerKind)
          else
            a2
        ) acc (h.names f.private.sinks)
      else
        acc
    ) { } kitFrags;

  shallowKitRef =
    mods: kinds: shallowSinks: kn:
    (
      kitFrags:
      (
        privSinks:
        (kitOwnSinks: {
          roleNames = h.uniq (
            b.concatMap (f: h.names ((kitsMod.normalizeKitDecl kitOwnSinks f).norm.roles or { })) kitFrags
          );
          aspectNames = h.uniq (
            b.concatMap (f: if b.isAttrs (f.aspects or null) then h.names f.aspects else [ ]) kitFrags
          );
          inherit
            kinds
            mkKindRef
            mkSinkRef
            mkRelRef
            ;
          private = {
            aspects = h.uniq (
              b.concatMap (
                f: if b.isAttrs (f.private.aspects or null) then h.names f.private.aspects else [ ]
              ) kitFrags
            );
            kinds = h.uniq (
              b.concatMap (
                f: if b.isAttrs (f.private.kinds or null) then h.names f.private.kinds else [ ]
              ) kitFrags
            );
            relations = h.uniq (
              b.concatMap (
                f: if b.isAttrs (f.private.relations or null) then h.names f.private.relations else [ ]
              ) kitFrags
            );
            invariants = h.uniq (
              b.concatMap (
                f: if b.isAttrs (f.private.invariants or null) then h.names f.private.invariants else [ ]
              ) kitFrags
            );
            sinks = privSinks;
          };
        })
          (shallowSinks ++ h.names privSinks)
      )
        (shallowKitPrivateSinks kitFrags)
    )
      (b.filter b.isAttrs (map (m: m.yen.kits.${kn} or null) mods));

  # Private kinds join the kind map as `_kit_<kit>_<kind>`; private sinks join their owner kind.
  injectKitKindsAndSinks =
    rawKits: rawKindsMap:
    b.foldl'
      (
        acc: kn:
        b.foldl' (
          kinds: owner:
          (
            target:
            if target == null || !(b.isAttrs rawKits.${kn}.private.sinks.${owner}) then
              kinds
            else
              kinds
              // {
                ${target} = (kinds.${target} or { }) // {
                  sinks =
                    (kinds.${target}.sinks or { }) // prefixedNames "_kit_${kn}_" rawKits.${kn}.private.sinks.${owner};
                };
              }
          )
            (
              if kinds ? ${owner} then
                owner
              else if kinds ? "_kit_${kn}_${owner}" then
                "_kit_${kn}_${owner}"
              else
                null
            )
        ) acc (b.attrNames (attrsOr (rawKits.${kn}.private.sinks or null)))
      )
      (b.foldl' (
        acc: kn: acc // prefixedNames "_kit_${kn}_" (attrsOr (rawKits.${kn}.private.kinds or null))
      ) rawKindsMap (b.attrNames rawKits))
      (b.attrNames rawKits);

  prefixedNames =
    prefix: m:
    b.listToAttrs (
      h.mapAttrsToList (name: value: {
        name = "${prefix}${name}";
        inherit value;
      }) m
    );

  kitAspectFrags =
    rawKits:
    b.concatLists (
      h.mapAttrsToList (
        kn: kd:
        (pubFrags: privFrags: pubFrags ++ privFrags)
          (
            if b.isAttrs (kd.aspects or null) then
              h.mapAttrsToList (aName: body: {
                path = [
                  "kit:${kn}"
                  aName
                ];
                key = "kit:${kn}.${aName}";
                origin = "kit:${kn}.aspects.${aName}";
                fileIdx = 0;
                inherit body;
              }) kd.aspects
            else
              [ ]
          )
          (
            if b.isAttrs (kd.private.aspects or null) then
              h.mapAttrsToList (aName: body: {
                path = [ "_kit:${kn}:${aName}" ];
                key = "_kit:${kn}:${aName}";
                origin = "kit:${kn}.private.aspects.${aName}";
                fileIdx = 0;
                inherit body;
              }) kd.private.aspects
            else
              [ ]
          )
      ) rawKits
    );

  kitRelationsMap =
    rawKits:
    b.foldl' (
      acc: kn: acc // prefixedNames "_kit_${kn}_" (attrsOr (rawKits.${kn}.private.relations or null))
    ) { } (b.attrNames rawKits);

  trieOrigins = trie: path: (n: if n != null then n.origins else [ ]) (trieAt path trie);

  # Invariants declared outside `yen.invariants`: { name; value; origins; }.
  aspectInvariants =
    aspects:
    b.concatLists (
      h.mapAttrsToList (
        aKey: asp:
        b.genList (i: {
          name = if b.length asp.invariants == 1 then "aspect:${aKey}" else "aspect:${aKey}#${toString i}";
          value = b.elemAt asp.invariants i;
          origins = asp.origins;
        }) (b.length asp.invariants)
      ) aspects
    );

  kitInvariants =
    trie: rawKits:
    b.concatLists (
      h.mapAttrsToList (
        kn: kit:
        h.mapAttrsToList (name: value: {
          name = "kit:${kn}.${name}";
          inherit value;
          origins = trieOrigins trie [
            "kits"
            kn
            "invariants"
            name
          ];
        }) (attrsOr (kit.invariants or null))
        ++ h.mapAttrsToList (name: value: {
          name = "_kit_${kn}_${name}";
          inherit value;
          origins = trieOrigins trie [
            "kits"
            kn
            "private"
            "invariants"
            name
          ];
        }) (attrsOr (kit.private.invariants or null))
        ++ b.concatLists (
          h.mapAttrsToList (
            rn: role:
            (
              invs:
              h.optional (invs != [ ]) {
                name = "krole:${kn}.${rn}";
                value = if b.length invs == 1 then b.head invs else invs;
                origins = trieOrigins trie [
                  "kits"
                  kn
                ];
              }
            )
              (if role ? invariant then b.filter b.isFunction (h.toList role.invariant) else [ ])
          ) (attrsOr (kit.roles or null))
        )
      ) rawKits
    );

  # ── Build lazy `refEnv` purely from shallow module shapes (ZERO trie forcing -> ZERO cycles!) ──
  buildRefEnv =
    mods: decl:
    (
      kRefs:
      self.api
      // {
        kinds = kRefs;
        inherit (kRefs) root;
        aspects = aspMod.shallowAspectTree decl.shallowSinks mods;
        kits = h.genAttrs (shallowSectionKeys decl.defs "kits") (
          kn: kitsMod.mkKitRef kn (shallowKitRef mods decl.kinds decl.shallowSinks kn)
        );
        assemblies = h.genAttrs (shallowSectionKeys decl.defs "assemblies") (
          an: decl.assemblies.${an}.ref or (kitsMod.mkAsmRef an "" [ ])
        );
        relations = h.genAttrs (shallowSectionKeys decl.defs "relations") mkRelRef;
        facts = mkFacts decl.kinds;
        inherit (decl) helpers labels;
      }
      // h.genAttrs (b.filter (tk: tk != "root") decl.topKindNames) (
        tk: h.genAttrs (shallowSectionKeys decl.defs tk) (mkInstRef [ tk ])
      )
    )
      (
        h.genAttrs decl.topKindNames (
          tk:
          mkKindRef decl.kinds [ tk ] (
            b.attrNames (b.foldl' (acc: tree: acc // attrsOr (tree.${tk}.kinds or null)) { } decl.kindTrees)
          )
        )
      );

  # ── Build complete Stage 2 declarations ──
  # The parts of Stage 2; each reads the ones it needs, and nothing forces the trie but its origins.
  partsOf =
    mods:
    h.fix (p: {
      defs = defsOf mods;
      trie = buildTrie mods;
      kindTrees = sectionTrees p.defs "kinds";
      shallowSinks = shallowSinkNamesOf p.kindTrees;
      topKindNames = h.uniqStrings ([ "root" ] ++ shallowSectionKeys p.defs "kinds");
      section = sectionOf p.defs;
      rawKinds = p.section "kinds" { };
      rawKits = p.section "kits" { };
      flatKinds = flattenKindsAt [ ] (
        injectKitKindsAndSinks (attrsOr p.rawKits.value) ({ root = { }; } // attrsOr p.rawKinds.value)
      );

      inheritance = resolveKindsInheritance p.flatKinds;
      inherit (p.inheritance) kinds;
      allSinkNames = h.namesIn (map (kd: kd.sinks) (b.attrValues p.kinds));
      kits = kitsMod.normalizeAll p.allSinkNames (attrsOr p.rawKits.value);
      aspects = aspMod.extractAspectsWith (kitAspectFrags p.kits) mods p.kinds p.allSinkNames;
      rawAssemblies = p.section "assemblies" { };
      assemblies = kitsMod.expandAll {
        inherit (p) kinds kits;
        inherit (p.inheritance) subtypes;
        refBuilders = {
          inherit mkKindRef mkSinkRef mkRelRef;
        };
      } p.rawAssemblies.value;
      helpers = p.section "helpers" { };
      relations = p.section "relations" { };
      invariants = p.section "invariants" { };
      labels = p.section "labels" { };
      flake = p.section "flake" null;
      ownedInvariants = aspectInvariants p.aspects.aspects ++ kitInvariants p.trie p.kits;
      unknownTop = b.removeAttrs p.defs (reservedTop ++ p.topKindNames);
    });

  declare =
    mods:
    (p: {
      inherit (p)
        defs
        section
        kindTrees
        shallowSinks
        kinds
        allSinkNames
        topKindNames
        kits
        ;
      inherit (p.inheritance) subtypes supertypes;
      inherit (p.aspects) aspects;
      inherit (p.assemblies) assemblies;
      helpers = p.helpers.value;
      relations = attrsOr p.relations.value // kitRelationsMap p.kits;
      invariants = attrsOr p.invariants.value // b.listToAttrs p.ownedInvariants;
      queries = (p.section "queries" { }).value;
      labels = p.labels.value;
      flake = p.flake.value;
      declaredIn =
        b.listToAttrs (declaredEntries [ ] p.trie)
        // b.listToAttrs (
          map (x: {
            name = "invariants.${x.name}";
            value = x.origins;
          }) p.ownedInvariants
        );
      declErrors = b.concatLists [
        (if b.any (m: h.isOpaqueLeaf m.yen) mods then p.trie.errors else [ ])
        p.rawKinds.errors
        p.inheritance.errors
        (map (k: h.unknown "yen" [ "yen" k ] k (reservedTop ++ p.topKindNames)) (
          b.filter (k: p.unknownTop ? ${k}) (
            h.uniqStrings (b.concatMap (m: b.attrNames (attrsOr m.yen)) mods)
          )
        ))
        (b.concatLists (h.mapAttrsToList (k: d: validateKind p.kinds k d.raw) p.flatKinds))
        (collisionErrors p.kinds p.allSinkNames)
        (refEnvCollisions p.topKindNames)
        p.aspects.errors
        p.rawKits.errors
        p.rawAssemblies.errors
        p.assemblies.errors
        p.helpers.errors
        p.invariants.errors
        p.labels.errors
        p.flake.errors
      ];
    })
      (partsOf mods);
in
{
  inherit
    mkInstRef
    hasTargetKey
    buildRefEnv
    declare
    ;
}
