# Safe change staging (`stage`):
# Evaluates `change` WITH `base` args and full `base` fleet context so a change requesting
# `{ lib, yen, ... }:` can NEVER silently bypass `law-change`, `grants`, or `floor`!
{
  yen,
  floor,
  grants,
}:
let
  b = builtins;

  toList = x: if b.isList x then x else [ x ];
  hasPrefix =
    pre: s: b.stringLength s >= b.stringLength pre && b.substring 0 (b.stringLength pre) s == pre;

  edgeSig = e: "${e.sink}|${e.from}->${e.to}|${e.aspect}";

  isLawPath =
    p:
    p == "invariants"
    || hasPrefix "invariants." p
    || p == "labels"
    || hasPrefix "labels." p
    || p == "relations"
    || hasPrefix "relations." p
    || b.match ".*\\.invariants?($|\\..*)" p != null
    || b.match ".*\\.relations($|\\..*)" p != null;

  # Detect ANY law path whose declarations changed or were added between `before` and `after`!
  detectLawChanges =
    before: after:
    b.filter (
      p:
      isLawPath p
      && (
        !(before.declaredIn ? ${p})
        || b.length after.declaredIn.${p} > b.length before.declaredIn.${p}
        || after.declaredIn.${p} != before.declaredIn.${p}
      )
    ) (b.attrNames after.declaredIn);

  newEdgesOf =
    before: after:
    (oldSet: b.filter (e: !(oldSet ? ${edgeSig e})) after.graph.edges) (
      b.listToAttrs (
        map (e: {
          name = edgeSig e;
          value = true;
        }) before.graph.edges
      )
    );

  stage =
    {
      args ? { },
      base,
      change,
      grant ? null,
      minTrust ? null,
    }:
    (
      before: after:
      (
        lawChanged: addedEdges:
        (
          lawErrs: grantRes: floorRes:
          (
            newErrors: newViolations:
            (reasons: {
              ok = after.ok && lawErrs == [ ] && grantRes.ok && floorRes.ok;
              inherit
                before
                after
                lawChanged
                addedEdges
                newErrors
                newViolations
                reasons
                ;
              grantDenied = grantRes.denied;
              floorViolations = floorRes.violations;
              lean = {
                base = before.check.lean;
                staged = after.check.lean;
              };
            })
              (
                (if lawErrs != [ ] then [ "law-change" ] else [ ])
                ++ (if !grantRes.ok then [ "grant-denied" ] else [ ])
                ++ (if !floorRes.ok then [ "trust-floor" ] else [ ])
                ++ (if newErrors != [ ] then [ "new-errors" ] else [ ])
                ++ (if newViolations != [ ] then [ "new-violations" ] else [ ])
                ++ (if after.undefined != [ ] then [ "undefined" ] else [ ])
              )
          )
            (b.filter (e: !(b.elem e before.errors)) after.errors)
            (b.filter (v: !(b.elem v before.check.violations)) after.check.violations)
        )
          (
            if lawChanged != [ ] && !(grant != null && (grant.allowLaws or false)) then
              map (
                p:
                yen.errWith "stage" "staged change modified protected law path `yen.${p}`" {
                  code = "law-change";
                  path = [ p ];
                  fix = "remove changes to `invariants`, `relations`, or `labels` (or pass a grant with `allowLaws = true`)";
                }
              ) lawChanged
            else
              [ ]
          )
          (
            if grant == null then
              {
                ok = true;
                denied = [ ];
              }
            else
              grants.checkEdges grant addedEdges
          )
          (
            if minTrust == null then
              {
                ok = true;
                violations = [ ];
              }
            else
              floor.check after minTrust
          )
      )
        (detectLawChanges before after)
        (newEdgesOf before after)
    )
      (yen.eval {
        inherit args;
        modules = base;
      })
      (
        yen.eval {
          inherit args;
          modules = toList base ++ toList change;
        }
      );
in
{
  inherit stage;
}
