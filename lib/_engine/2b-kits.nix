# Stage 2b: First-class `yen.kits` & `yen.assemblies` expansion.
# Supports single-role shorthand, typed `slots`/`.bind`, kit `aspects`/`invariants`/`private`,
# role `use`/`drop`/`set`/`invariant`/`provides`, typed role settings & exports, min/max cardinality,
# and recursive `parts` composition (cycle-checked).
self:
let
  b = builtins;
  h = self._core.helpers;
  t = self._core.types;
  s = self._core.select;
  aspMod = self._engine."2a-aspects";

  roleMetaKeys = [
    "min"
    "max"
    "settings"
    "exports"
    "use"
    "drop"
    "set"
    "on"
    "order"
    "errors"
    "cycle"
    "wrap"
    "emit"
    "invariant"
    "provides"
  ];

  kitOnlyKeys = [
    "parts"
    "aspects"
    "invariants"
    "private"
    "slots"
  ];

  kitKeys = [ "roles" ] ++ kitOnlyKeys;

  privateKeys = [
    "kinds"
    "sinks"
    "aspects"
    "invariants"
    "relations"
  ];

  asmKeys = [
    "kit"
    "roles"
    "bind"
  ];

  # Normalize a kit declaration (supporting single-role shorthand without `roles`).
  isSingleRoleShape =
    allSinkNames: decl:
    b.isAttrs decl
    && !(decl ? roles)
    && b.any (k: b.elem k roleMetaKeys || b.elem k allSinkNames) (h.names decl);

  normalizeKitDecl =
    allSinkNames: decl:
    if !b.isAttrs decl then
      {
        norm = decl;
        isSingleRole = false;
      }
    else if isSingleRoleShape allSinkNames decl then
      {
        norm = (b.intersectAttrs (h.keySet kitOnlyKeys) decl) // {
          roles.default = b.removeAttrs decl kitOnlyKeys;
        };
        isSingleRole = true;
      }
    else
      {
        norm = decl;
        isSingleRole = (h.names (decl.roles or { })) == [ "default" ];
      };

  normalizeAll =
    allSinkNames: rawKits: b.mapAttrs (_: d: (normalizeKitDecl allSinkNames d).norm) rawKits;

  # First-class KitRoleRef (`kit.roles.<r>`), KitRef (callable + `.bind` + `aspects` + `private`),
  # AssemblyRoleRef, and AssemblyRef.
  mkKitRoleRef =
    kitName: roleName:
    s.attachMethods {
      __kitRole = {
        kit = kitName;
        role = roleName;
      };
      _key = "krole:${kitName}:${roleName}";
      kit = kitName;
      role = roleName;
    };

  mkKitRefWith =
    kitName: spec: extra:
    (
      kitRef:
      kitRef
      // {
        bind =
          bindings:
          mkKitRefWith kitName spec (
            extra
            // {
              __kitBind = (extra.__kitBind or { }) // bindings;
            }
          );
        __functor =
          kitSelf: callArg:
          if b.isAttrs callArg && (callArg ? __sel || h.isRef callArg) then
            {
              kit = kitSelf;
              roles = {
                default = callArg;
              };
            }
            // (if extra ? __kitBind then { bind = extra.__kitBind; } else { })
          else if b.isAttrs callArg && callArg ? bind then
            {
              kit = kitSelf;
              roles = b.removeAttrs callArg [ "bind" ];
              bind = (extra.__kitBind or { }) // callArg.bind;
            }
          else
            {
              kit = kitSelf;
              roles = callArg;
            }
            // (if extra ? __kitBind then { bind = extra.__kitBind; } else { });
      }
    )
      (
        {
          __kit = {
            name = kitName;
          };
          _key = "kit:${kitName}";
          name = kitName;
          roles = h.genAttrs (spec.roleNames or [ ]) (mkKitRoleRef kitName);
          aspects = h.genAttrs (spec.aspectNames or [ ]) (
            an:
            aspMod.mkAspectRef [
              "kit:${kitName}"
              an
            ] { }
          );
          private = {
            aspects = h.genAttrs (spec.private.aspects or [ ]) (
              an: aspMod.mkAspectRef [ "_kit:${kitName}:${an}" ] { }
            );
            kinds = h.genAttrs (spec.private.kinds or [ ]) (
              kn: spec.mkKindRef (spec.kinds or { }) [ "_kit_${kitName}_${kn}" ] [ ]
            );
            sinks = b.mapAttrs (sn: ownerKind: spec.mkSinkRef [ ownerKind ] "_kit_${kitName}_${sn}") (
              spec.private.sinks or { }
            );
            relations = h.genAttrs (spec.private.relations or [ ]) (rn: spec.mkRelRef "_kit_${kitName}_${rn}");
            invariants = h.genAttrs (spec.private.invariants or [ ]) (inName: "_kit_${kitName}_${inName}");
          };
        }
        // extra
      );

  mkKitRef = kitName: spec: mkKitRefWith kitName spec { };

  mkAsmRoleRef =
    asmName: kitName: roleName:
    s.attachMethods {
      __assemblyRole = {
        assembly = asmName;
        kit = kitName;
        role = roleName;
      };
      _key = "arole:${asmName}:${roleName}";
      assembly = asmName;
      kit = kitName;
      role = roleName;
    };

  mkAsmRef = asmName: kitName: roleNames: {
    __assembly = {
      name = asmName;
      kit = kitName;
    };
    _key = "asm:${asmName}";
    name = asmName;
    kit = kitName;
    roles = h.genAttrs roleNames (mkAsmRoleRef asmName kitName);
  };

  # Resolve role settings against the role's declared typed `settings` schema (supports nested groups).
  resolveRoleSettingsAt =
    subtypes: from: path: schema: raw:
    (
      unknownErrs:
      (fieldRes: {
        inherit (fieldRes) value;
        errors = unknownErrs ++ fieldRes.errors;
      })
        (
          b.foldl'
            (
              acc: k:
              (
                entry:
                if !(t.isType entry) && h.isPlainAttrs entry then
                  (sub: {
                    value = acc.value // {
                      ${k} = sub.value;
                    };
                    errors = acc.errors ++ sub.errors;
                  })
                    (
                      resolveRoleSettingsAt subtypes from (path ++ [ k ]) entry (
                        if h.isPlainAttrs (raw.${k} or null) then raw.${k} else { }
                      )
                    )
                else
                  (
                    ty:
                    if raw ? ${k} then
                      {
                        value = acc.value // {
                          ${k} = t.applyDefaults ty raw.${k};
                        };
                        errors = acc.errors ++ t.checkWith subtypes from (path ++ [ k ]) ty raw.${k};
                      }
                    else if ty.hasDefault then
                      {
                        value = acc.value // {
                          ${k} = t.applyDefaults ty ty.default;
                        };
                        inherit (acc) errors;
                      }
                    else
                      {
                        value = acc.value // {
                          ${k} = null;
                        };
                        errors = acc.errors ++ [
                          (h.errWith from "missing required setting `${h.renderKind (b.tail (path ++ [ k ]))}`" {
                            code = "missing-setting";
                            path = path ++ [ k ];
                            fix = "provide `settings.${
                              h.renderKind (b.tail (path ++ [ k ]))
                            }` in the assembly role configuration";
                          })
                        ];
                      }
                  )
                    (t.toType entry)
              )
                schema.${k}
            )
            {
              value = { };
              errors = [ ];
            }
            (h.names schema)
        )
    )
      (
        map (
          k:
          h.errWith from "unknown role setting `${k}`" {
            code = "unknown-setting";
            path = path ++ [ k ];
            near = h.near k (h.names schema);
            want = h.names schema;
            fix = "use one of the role's declared settings";
          }
        ) (b.filter (k: !(schema ? ${k})) (h.names raw))
      );

  resolveRoleSettings =
    subtypes: from: schema: raw:
    resolveRoleSettingsAt subtypes from [ "settings" ] schema raw;

  # Resolve assembly `.bind` against kit `slots` schema.
  resolveSlotsAt =
    subtypes: asmName: kitName: path: schema: raw:
    (
      unknownErrs:
      (fieldRes: {
        inherit (fieldRes) value;
        errors = unknownErrs ++ fieldRes.errors;
      })
        (
          b.foldl'
            (
              acc: k:
              (
                entry:
                if !(t.isType entry) && h.isPlainAttrs entry then
                  (sub: {
                    value = acc.value // {
                      ${k} = sub.value;
                    };
                    errors = acc.errors ++ sub.errors;
                  })
                    (
                      resolveSlotsAt subtypes asmName kitName (path ++ [ k ]) entry (
                        if h.isPlainAttrs (raw.${k} or null) then raw.${k} else { }
                      )
                    )
                else
                  (
                    ty:
                    if raw ? ${k} then
                      {
                        value = acc.value // {
                          ${k} = t.applyDefaults ty raw.${k};
                        };
                        errors =
                          acc.errors
                          ++ map (e: e // (if e.code == "type-mismatch" then { code = "slot-type-mismatch"; } else { })) (
                            t.checkWith subtypes "assembly:${asmName}" (path ++ [ k ]) ty raw.${k}
                          );
                      }
                    else if ty.hasDefault then
                      {
                        value = acc.value // {
                          ${k} = t.applyDefaults ty ty.default;
                        };
                        inherit (acc) errors;
                      }
                    else
                      {
                        value = acc.value // {
                          ${k} = null;
                        };
                        errors = acc.errors ++ [
                          (h.errWith "assembly:${asmName}"
                            "missing required slot `${h.renderKind (b.tail (path ++ [ k ]))}` for kit `${kitName}`"
                            {
                              code = "slot-missing";
                              assembly = asmName;
                              kit = kitName;
                              slot = h.renderKind (b.tail (path ++ [ k ]));
                              path = path ++ [ k ];
                              want = ty.desc;
                              fix = "provide `.bind { ${h.renderKind (b.tail (path ++ [ k ]))} = ...; }` or `bind.${
                                h.renderKind (b.tail (path ++ [ k ]))
                              } = ...;`";
                            }
                          )
                        ];
                      }
                  )
                    (t.toType entry)
              )
                schema.${k}
            )
            {
              value = { };
              errors = [ ];
            }
            (h.names schema)
        )
    )
      (
        map (
          k:
          h.errWith "assembly:${asmName}" "unknown slot `${k}` for kit `${kitName}`" {
            code = "unknown-field";
            assembly = asmName;
            kit = kitName;
            path = path ++ [ k ];
            near = h.near k (h.names schema);
            want = h.names schema;
            fix = "use one of kit `${kitName}`'s declared `slots`";
          }
        ) (b.filter (k: !(schema ? ${k})) (h.names raw))
      );

  resolveSlots =
    subtypes: asmName: kitName: schema: rawBind:
    if !b.isAttrs schema then
      {
        value = { };
        errors = [
          (h.errWith "kit:${kitName}" "kit `${kitName}`: `slots` must be an attrset of types" {
            code = "bad-settings";
            path = [
              "kits"
              kitName
              "slots"
            ];
            fix = "write `slots.<name> = yen.types.<type>;`";
          })
        ];
      }
    else if !b.isAttrs rawBind then
      {
        value = { };
        errors = [
          (h.errWith "assembly:${asmName}" "assembly `${asmName}` `bind` must be an attrset" {
            code = "bad-assembly";
            path = [
              "assemblies"
              asmName
              "bind"
            ];
            fix = "pass `{ <slot> = <value>; }` to `.bind`";
          })
        ];
      }
    else
      resolveSlotsAt subtypes asmName kitName [ "bind" ] schema rawBind;

  # Normalize a role binding in an assembly (`{ at; settings ? {}; }` or bare selector -> `{ at = sel; settings = {}; }`).
  normRoleSpec =
    raw:
    if b.isAttrs raw && !(h.isRef raw) && !(raw ? __sel) && (raw ? at || raw ? settings) then
      {
        at = raw.at or s.none;
        settings = raw.settings or { };
        badKeys = b.filter (
          k:
          !(b.elem k [
            "at"
            "settings"
          ])
        ) (h.names raw);
      }
    else
      {
        at = raw;
        settings = { };
        badKeys = [ ];
      };

  isTargetRef =
    x:
    (r: h.isAspectRef r || h.isKitRoleRef r || h.isAssemblyRoleRef r) (
      if b.isAttrs x && x ? __yenBind then x.__yenBind else x
    );

  isStaticProviderAst =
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
      b.all isStaticProviderAst ast.items
    else if ast.__sel == "not" || ast.__sel == "via" then
      isStaticProviderAst ast.item
    else
      false;

  validateRoleDecl =
    kitName: roleName: roleDecl:
    (
      from:
      (
        invErrs:
        (
          useErrs:
          (
            dropErrs:
            (provErrs: invErrs ++ useErrs ++ dropErrs ++ provErrs) (
              if !(roleDecl ? provides) then
                [ ]
              else if !b.isAttrs roleDecl.provides then
                [
                  (h.errWith from "`provides` must be an attrset `{ fields = { ... }; }`" {
                    code = "bad-provider";
                    fix = "write `provides.fields.<field> = { ... }: ...;`";
                  })
                ]
              else
                map (
                  k:
                  h.errWith from "unknown key `${k}` in `provides`" {
                    code = "bad-provider";
                    near = h.near k [ "fields" ];
                    want = [ "fields" ];
                    fix = "use `provides.fields = { ... };`";
                  }
                ) (b.filter (k: k != "fields") (h.names roleDecl.provides))
                ++ (
                  if !(roleDecl.provides ? fields) then
                    [ ]
                  else if !b.isAttrs roleDecl.provides.fields then
                    [
                      (h.errWith from "`provides.fields` must be an attrset of field providers" {
                        code = "bad-provider";
                        fix = "write `provides.fields.<field> = { ... }: ...;`";
                      })
                    ]
                  else
                    b.concatLists (
                      h.mapAttrsToList (
                        fnName: pv:
                        if h.isCallable pv then
                          [ ]
                        else if
                          b.isAttrs pv
                          && pv ? value
                          && b.all (
                            k:
                            b.elem k [
                              "reads"
                              "value"
                            ]
                          ) (h.names pv)
                          && (!(pv ? reads) || (b.isList pv.reads && b.all h.isFieldRef pv.reads))
                        then
                          [ ]
                        else
                          [
                            (h.errWith from
                              "`provides.fields.${fnName}` must be a function or `{ reads ? []; value; }` with FieldRefs"
                              {
                                code = "bad-provider";
                                field = fnName;
                                fix = "pass a function `{ ... }: ...` or `{ reads = [ yen.kinds.<k>.fields.<f> ]; value = ...; }`";
                              }
                            )
                          ]
                      ) roleDecl.provides.fields
                    )
                )
            )
          )
            (
              if !(roleDecl ? drop) then
                [ ]
              else
                (
                  dList:
                  map (
                    _:
                    h.errWith from "`drop` entries must be AspectRef, KitRoleRef, or AssemblyRoleRef" {
                      code = "bad-assembly";
                      fix = "pass `yen.aspects.<name>` or `yen.kits.<k>.roles.<r>` in `drop`";
                    }
                  ) (b.filter (x: !(isTargetRef x)) dList)
                )
                  (
                    if b.isAttrs roleDecl.drop && (roleDecl.drop ? self || roleDecl.drop ? subtree) then
                      h.toList (roleDecl.drop.self or [ ]) ++ h.toList (roleDecl.drop.subtree or [ ])
                    else
                      h.toList roleDecl.drop
                  )
            )
        )
          (
            if !(roleDecl ? use) then
              [ ]
            else
              map (
                _:
                h.errWith from "`use` entries must be AspectRef, KitRoleRef, or AssemblyRoleRef" {
                  code = "bad-assembly";
                  fix = "pass `yen.aspects.<name>` or `yen.kits.<k>.roles.<r>` in `use`";
                }
              ) (b.filter (x: !(isTargetRef x)) (h.toList roleDecl.use))
          )
      )
        (
          if !(roleDecl ? invariant) then
            [ ]
          else
            (
              xs:
              h.optional (xs == [ ] || !b.all b.isFunction xs) (
                h.errWith from
                  "role `${roleName}` in kit `${kitName}`: `invariant` must be a rule function `{ H, ... }: { bad = H; pos = [ ... ]; }` or list of them"
                  {
                    code = "invariant-data";
                    kit = kitName;
                    role = roleName;
                    path = [
                      "kits"
                      kitName
                      "roles"
                      roleName
                      "invariant"
                    ];
                    fix = "write `invariant = { H, ... }: { bad = H; pos = [ ... ]; };`";
                  }
              )
            )
              (h.toList roleDecl.invariant)
        )
    )
      "kit:${kitName}.roles.${roleName}";

  # Recursively expand an assembly and its kit's `parts` (cycle-checked by kit stack).
  expandOne =
    ctx: stack: asmName: decl:
    if !b.isAttrs decl || !(decl ? kit) then
      {
        assemblies = { };
        errors = [
          (h.errWith "assembly:${asmName}" "assembly `${asmName}` must specify a `kit` reference" {
            code = "bad-assembly";
            path = [
              "assemblies"
              asmName
            ];
            fix = "write `yen.assemblies.${asmName} = yen.kits.<name> { ... };`";
          })
        ];
      }
    else if !(h.isKitRef decl.kit) then
      {
        assemblies = { };
        errors = [
          (h.errWith "assembly:${asmName}" "assembly `${asmName}` `kit` must be a `yen.kits.<name>` ref" {
            code = "bad-assembly";
            path = [
              "assemblies"
              asmName
              "kit"
            ];
            fix = "pass `yen.kits.<name>` instead of a string or raw value";
          })
        ];
      }
    else if !(ctx.kits ? ${decl.kit.__kit.name}) then
      {
        assemblies = { };
        errors = [
          (h.errWith "assembly:${asmName}" "unknown kit `${decl.kit.__kit.name}`" {
            code = "unknown-kit";
            near = h.near decl.kit.__kit.name (h.names ctx.kits);
            want = h.names ctx.kits;
            fix = "declare `yen.kits.${decl.kit.__kit.name}` or import the kit module";
          })
        ];
      }
    else if stack ? ${decl.kit.__kit.name} then
      {
        assemblies = { };
        errors = [
          (h.errWith "assembly:${asmName}" "cyclic kit composition involving `${decl.kit.__kit.name}`" {
            code = "kit-cycle";
            kit = decl.kit.__kit.name;
            fix = "break the `parts` cycle between kits";
          })
        ];
      }
    else
      expandResolved ctx (stack // { ${decl.kit.__kit.name} = true; }) asmName decl.kit.__kit.name
        ctx.kits.${decl.kit.__kit.name}
        (decl.roles or { })
        (decl.bind or (decl.kit.__kitBind or { }))
        (
          map (k: h.unknown "assembly:${asmName}" [ "assemblies" asmName k ] k asmKeys) (
            b.filter (k: !(b.elem k asmKeys)) (h.names decl)
          )
        );

  expandRole =
    ctx: asmName: kitName: roleName: roleDecl: rawRoleSpec:
    (
      spec:
      (
        resolved:
        (provSelErrs: {
          name = roleName;
          at = s.toAst spec.at;
          settings = resolved.value;
          min = roleDecl.min or 0;
          max = roleDecl.max or null;
          exportsSchema = roleDecl.exports or { };
          use = h.toList (roleDecl.use or [ ]);
          drop = roleDecl.drop or [ ];
          set = h.toList (roleDecl.set or [ ]);
          invariants =
            if roleDecl ? invariant then b.filter b.isFunction (h.toList roleDecl.invariant) else [ ];
          provides = if b.isAttrs (roleDecl.provides or null) then roleDecl.provides else { };
          decl = roleDecl;
          ref = mkAsmRoleRef asmName kitName roleName;
          kitRoleRef = mkKitRoleRef kitName roleName;
          errors =
            map (
              k:
              h.unknown "assembly:${asmName}.${roleName}" [ "assemblies" asmName "roles" roleName k ] k [
                "at"
                "settings"
              ]
            ) spec.badKeys
            ++ s.validate ctx.kinds "assembly:${asmName}.${roleName}" null spec.at
            ++ provSelErrs
            ++ resolved.errors;
        })
          (
            if (roleDecl.provides.fields or { }) == { } then
              [ ]
            else
              (
                atAst:
                h.optional (s.hasDownward spec.at || !(isStaticProviderAst atAst)) (
                  h.errWith "assembly:${asmName}.${roleName}"
                    "provider role `${roleName}` in assembly `${asmName}` cannot use dynamic or downward `at` axes"
                    {
                      code = "bad-provider";
                      assembly = asmName;
                      role = roleName;
                      fix = "use static kind, instance, `where`, `via`, `all`, `anyOf`, or `not` selectors on `provides.fields` roles";
                    }
                )
              )
                (s.toAst spec.at)
          )
      )
        (
          resolveRoleSettings ctx.subtypes "assembly:${asmName}.${roleName}" (roleDecl.settings or { }
          ) spec.settings
        )
    )
      (normRoleSpec rawRoleSpec);

  normSingleRoleArgs =
    knownRoles: rawRoles:
    if knownRoles == [ "default" ] && !(rawRoles ? default) then
      if b.isAttrs rawRoles && !(h.isRef rawRoles) && !(rawRoles ? __sel) then
        if rawRoles == { } then
          { }
        else if rawRoles ? at || rawRoles ? settings then
          { default = rawRoles; }
        else
          rawRoles
      else
        { default = rawRoles; }
    else
      rawRoles;

  kitRefForCtx =
    ctx: kitName: kitDecl:
    mkKitRef kitName {
      roleNames = h.names (kitDecl.roles or { });
      aspectNames = h.names (kitDecl.aspects or { });
      inherit (ctx) kinds;
      inherit (ctx.refBuilders) mkKindRef mkSinkRef mkRelRef;
      private = {
        aspects = h.names (kitDecl.private.aspects or { });
        kinds = h.names (kitDecl.private.kinds or { });
        relations = h.names (kitDecl.private.relations or { });
        invariants = h.names (kitDecl.private.invariants or { });
        sinks = b.foldl' (
          acc: ownerKind:
          acc
          // h.genAttrs (
            if b.isAttrs (kitDecl.private.sinks.${ownerKind} or null) then
              h.names kitDecl.private.sinks.${ownerKind}
            else
              [ ]
          ) (_: ownerKind)
        ) { } (if b.isAttrs (kitDecl.private.sinks or null) then h.names kitDecl.private.sinks else [ ]);
      };
    };

  expandResolved =
    ctx: stack: asmName: kitName: kitDecl: rawRolesInput: rawBind: topErrs:
    (
      knownRoles:
      (
        rawRoles:
        (
          slotsRes:
          (
            unknownRoleErrs:
            (
              rolesMap:
              (
                asmRef:
                (
                  partDecls:
                  (partsExpanded: {
                    assemblies = {
                      ${asmName} = {
                        name = asmName;
                        kit = kitName;
                        ref = asmRef;
                        roles = rolesMap;
                        slots = slotsRes.value;
                      };
                    }
                    // partsExpanded.assemblies;
                    errors =
                      topErrs
                      ++ slotsRes.errors
                      ++ unknownRoleErrs
                      ++ b.concatLists (h.mapAttrsToList (_: r: r.errors) rolesMap)
                      ++ partsExpanded.errors;
                  })
                    (
                      b.foldl'
                        (
                          acc: partName:
                          (sub: {
                            assemblies = acc.assemblies // sub.assemblies;
                            errors = acc.errors ++ sub.errors;
                          })
                            (expandOne ctx stack "${asmName}/${partName}" partDecls.${partName})
                        )
                        {
                          assemblies = { };
                          errors = [ ];
                        }
                        (h.names partDecls)
                    )
                )
                  (
                    if kitDecl ? parts && b.isFunction kitDecl.parts then
                      kitDecl.parts {
                        assembly = asmRef;
                        kit = kitRefForCtx ctx kitName kitDecl;
                        slots = slotsRes.value;
                        roles = b.mapAttrs (_: r: {
                          inherit (r) at settings ref;
                        }) rolesMap;
                      }
                    else
                      { }
                  )
              )
                (mkAsmRef asmName kitName knownRoles)
            )
              (
                h.genAttrs knownRoles (
                  rn: expandRole ctx asmName kitName rn kitDecl.roles.${rn} (rawRoles.${rn} or s.none)
                )
              )
          )
            (
              map (
                rn:
                h.errWith "assembly:${asmName}" "kit `${kitName}` has no role `${rn}`" {
                  code = "unknown-role";
                  assembly = asmName;
                  kit = kitName;
                  role = rn;
                  near = h.near rn knownRoles;
                  want = knownRoles;
                  fix = "use one of kit `${kitName}`'s declared roles";
                }
              ) (b.filter (rn: !(b.elem rn knownRoles)) (h.names rawRoles))
            )
        )
          (resolveSlots ctx.subtypes asmName kitName (kitDecl.slots or { }) rawBind)
      )
        (normSingleRoleArgs knownRoles rawRolesInput)
    )
      (h.names (kitDecl.roles or { }));

  validateKitDecl =
    kinds: kitName: decl:
    if !b.isAttrs decl then
      [
        (h.errWith "kit:${kitName}" "kit `${kitName}` must be an attrset" {
          code = "bad-assembly";
          path = [
            "kits"
            kitName
          ];
          fix = "write `yen.kits.${kitName} = { roles = { ... }; };`";
        })
      ]
    else
      map (k: h.unknown "kit:${kitName}" [ "kits" kitName k ] k kitKeys) (
        b.filter (k: !(b.elem k kitKeys)) (h.names decl)
      )
      ++ (
        if decl ? private then
          if !b.isAttrs decl.private then
            [
              (h.errWith "kit:${kitName}" "kit `${kitName}` `private` must be an attrset" {
                code = "bad-assembly";
                path = [
                  "kits"
                  kitName
                  "private"
                ];
                fix = "write `private = { kinds?; sinks?; aspects?; invariants?; relations?; };`";
              })
            ]
          else
            map (k: h.unknown "kit:${kitName}.private" [ "kits" kitName "private" k ] k privateKeys) (
              b.filter (k: !(b.elem k privateKeys)) (h.names decl.private)
            )
            ++ b.concatMap (
              ownerKind:
              h.optional (!(kinds ? ${ownerKind}) && !(kinds ? "_kit_${kitName}_${ownerKind}")) (
                h.errWith "kit:${kitName}.private.sinks"
                  "kit `${kitName}` private sink owner kind `${ownerKind}` is unknown"
                  {
                    code = "unknown-kind";
                    near = h.near ownerKind (h.names kinds);
                    want = h.names kinds;
                    fix = "declare `private.sinks.<declaredKind>.<sinkName> = ...;`";
                  }
              )
            ) (if b.isAttrs (decl.private.sinks or null) then h.names decl.private.sinks else [ ])
        else
          [ ]
      )
      ++ b.concatLists (
        h.mapAttrsToList (validateRoleDecl kitName) (
          if b.isAttrs (decl.roles or null) then decl.roles else { }
        )
      );

  expandAll =
    ctx: rawAssemblies:
    b.foldl'
      (
        acc: asmName:
        (res: {
          assemblies = acc.assemblies // res.assemblies;
          errors = acc.errors ++ res.errors;
        })
          (expandOne ctx { } asmName rawAssemblies.${asmName})
      )
      {
        assemblies = { };
        errors = b.concatLists (h.mapAttrsToList (validateKitDecl ctx.kinds) ctx.kits);
      }
      (h.names rawAssemblies);
in
{
  inherit
    roleMetaKeys
    kitKeys
    normalizeKitDecl
    normalizeAll
    mkKitRoleRef
    mkKitRef
    mkAsmRoleRef
    mkAsmRef
    expandAll
    ;
}
