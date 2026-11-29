# Stage 2b: First-class `yen.kits` & `yen.assemblies` expansion.
# Supports typed role settings, typed assembly-isolated exports, min/max role cardinality,
# recursive `parts` composition (cycle-checked), and zero per-fleet boilerplate.
self:
let
  b = builtins;
  h = self._core.helpers;
  t = self._core.types;
  s = self._core.select;
  c = self._core.cycle;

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
  ];

  kitKeys = [
    "roles"
    "parts"
  ];

  asmKeys = [
    "kit"
    "roles"
  ];

  # Build first-class KitRef (callable via `__functor` -> `{ kit = self; roles = spec; }`)
  # and KitRoleRefs (`kit.roles.<r>` with fluent `at` selector methods!).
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

  mkKitRef = kitName: roleNames: {
    __kit = {
      name = kitName;
    };
    _key = "kit:${kitName}";
    name = kitName;
    roles = h.genAttrs roleNames (mkKitRoleRef kitName);
    __functor = kitSelf: spec: {
      kit = kitSelf;
      roles = spec;
    };
  };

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
                          ${k} = raw.${k};
                        };
                        errors = acc.errors ++ t.checkWith subtypes from (path ++ [ k ]) ty raw.${k};
                      }
                    else if ty.hasDefault then
                      {
                        value = acc.value // {
                          ${k} = ty.default;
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
        (
          map (k: h.unknown "assembly:${asmName}" [ "assemblies" asmName k ] k asmKeys) (
            b.filter (k: !(b.elem k asmKeys)) (h.names decl)
          )
        );

  expandRole =
    ctx: asmName: kitName: roleName: roleDecl: rawRoleSpec:
    (
      spec:
      (resolved: {
        name = roleName;
        at = s.toAst spec.at;
        settings = resolved.value;
        min = roleDecl.min or 0;
        max = roleDecl.max or null;
        exportsSchema = roleDecl.exports or { };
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
          ++ resolved.errors;
      })
        (
          resolveRoleSettings ctx.subtypes "assembly:${asmName}.${roleName}" (roleDecl.settings or { }
          ) spec.settings
        )
    )
      (normRoleSpec rawRoleSpec);

  expandResolved =
    ctx: stack: asmName: kitName: kitDecl: rawRoles: topErrs:
    (
      knownRoles:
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
                  };
                }
                // partsExpanded.assemblies;
                errors =
                  topErrs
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
                    kit = mkKitRef kitName knownRoles;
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
      (h.names (kitDecl.roles or { }));

  validateKitDecl =
    kitName: decl:
    map (k: h.unknown "kit:${kitName}" [ "kits" kitName k ] k kitKeys) (
      b.filter (k: !(b.elem k kitKeys)) (h.names decl)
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
        errors = b.concatLists (h.mapAttrsToList validateKitDecl ctx.kits);
      }
      (h.names rawAssemblies);
in
{
  inherit
    roleMetaKeys
    kitKeys
    mkKitRoleRef
    mkKitRef
    mkAsmRoleRef
    mkAsmRef
    expandAll
    ;
}
