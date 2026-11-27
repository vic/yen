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
    "order"
    "errors"
    "cycle"
    "wrap"
    "emit"
  ];

  # First-class AspectRef: fluent selector methods + `.bind` / `__functor` for settings binding!
  mkAspectRef =
    path:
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
    )
      {
        __aspect = {
          inherit path;
        };
        _key = "aspect:${h.renderKind path}";
        inherit path;
      };

  # Decide whether an attrset node under `yen.aspects` is an aspect leaf vs a namespace group.
  isAspectLeaf =
    allSinkNames: raw:
    !b.isAttrs raw
    || raw == { }
    || b.any (k: b.elem k aspectMetaKeys || b.elem k allSinkNames) (h.names raw);

  # Collect raw per-file aspect fragments at path `prefix` from a single module's `aspects` tree.
  collectModuleAspects =
    allSinkNames: origin: fileIdx: prefix: tree:
    if !b.isAttrs tree then
      [ ]
    else if prefix != [ ] && isAspectLeaf allSinkNames tree then
      [
        {
          path = prefix;
          key = h.renderKind prefix;
          inherit origin fileIdx;
          body = tree;
        }
      ]
    else
      b.concatMap (k: collectModuleAspects allSinkNames origin fileIdx (prefix ++ [ k ]) tree.${k}) (
        h.names tree
      );

  # Shallow namespace tree builder for lazy `refEnv.aspects` (NEVER forces RHS values!)
  shallowAspectTreeAt =
    allSinkNames: mods: path:
    (
      nodes:
      (
        subKeys:
        if
          path != [ ]
          && (subKeys == [ ] || b.any (k: b.elem k aspectMetaKeys || b.elem k allSinkNames) subKeys)
        then
          mkAspectRef path
        else
          h.genAttrs subKeys (k: shallowAspectTreeAt allSinkNames mods (path ++ [ k ]))
      )
        (h.uniq (b.concatMap h.names nodes))
    )
      (b.filter b.isAttrs (map (m: h.getAt ([ "aspects" ] ++ path) m.yen) mods));

  # Merge settings schemas across multiple fragments of the same aspect (`two-answers` on clash).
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
          b.foldl' (
            a2: sk:
            if a2.schema ? ${sk} && !(h.same a2.schema.${sk} f.body.settings.${sk}) then
              a2
              // {
                errors = a2.errors ++ [
                  (h.errWith f.origin "aspect `${key}`: conflicting `settings.${sk}` declarations" {
                    code = "two-answers";
                    path = [
                      "aspects"
                      key
                      "settings"
                      sk
                    ];
                    fix = "declare `settings.${sk}` once";
                  })
                ];
              }
            else
              a2
              // {
                schema = a2.schema // {
                  ${sk} = f.body.settings.${sk};
                };
              }
          ) acc (h.names f.body.settings)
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
                (atErrs: {
                  inherit path key;
                  ref = mkAspectRef path;
                  at = mergedAt;
                  hasExplicitAt = atList != [ ];
                  use = b.concatMap (f: h.toList (f.body.use or [ ])) frags;
                  dropSelf = b.concatMap (f: (normDropEntry (f.body.drop or [ ])).self) frags;
                  dropSubtree = b.concatMap (f: (normDropEntry (f.body.drop or [ ])).subtree) frags;
                  set = b.concatMap (f: h.toList (f.body.set or [ ])) frags;
                  settingsSchema = settingsRes.schema;
                  order = h.first (x: x != null) (map (f: f.body.order or null) frags);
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
                  errors = settingsRes.errors ++ badSinkErrs ++ atErrs;
                })
                  (b.concatMap (f: if f.body ? at then s.validate kinds f.origin null f.body.at else [ ]) frags)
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

  extractAspects =
    mods: kinds: allSinkNames:
    (
      rawFrags:
      (
        grouped:
        (
          baseAspects:
          (allAspects: {
            aspects = allAspects;
            errors = b.concatLists (h.mapAttrsToList (_: a: a.errors) allAspects);
          })
            (expandOnAll kinds allSinkNames baseAspects)
        )
          (b.mapAttrs (combineAspect kinds allSinkNames) grouped)
      )
        (b.groupBy (f: f.key) rawFrags)
    )
      (
        b.concatMap (
          m:
          if b.isAttrs (m.yen.aspects or null) then
            collectModuleAspects allSinkNames m.origin m.idx [ ] m.yen.aspects
          else
            [ ]
        ) mods
        ++ kindOwnedFrags kinds
        ++ kindDefaultFrags kinds
      );
in
{
  inherit
    aspectMetaKeys
    mkAspectRef
    shallowAspectTreeAt
    extractAspects
    ;
}
