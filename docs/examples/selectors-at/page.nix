# Guide: Relational `at` selectors (`where`, `parent`, `under`, `nearest`, `has`, `via`, `targetOf`, `self`).
{
  yen,
  yenPkg,
  ...
}:
let
  res = yenPkg.eval (
    {
      yen,
      at,
      types,
      reduce,
      ...
    }:
    {
      yen.kinds.cluster = {
        fields.prod = types.opt types.bool false;
        spawns.host = yen.lib.pointing yen.kinds.host.fields.cluster yen.host;
      };
      yen.kinds.host = {
        fields = {
          cluster = yen.kinds.cluster;
          primary = types.maybe yen.kinds.host;
        };
        sinks.roles = {
          reduce = reduce.set;
          into.out =
            { host, roles, ... }:
            {
              roles.${host.name} = roles;
            };
        };
      };
      yen.kinds.root.spawns.cluster = _: yen.cluster;

      yen.cluster.eu.prod = true;
      yen.host.db1.cluster = yen.cluster.eu;
      yen.host.app1 = {
        cluster = yen.cluster.eu;
        primary = yen.host.db1;
      };

      # Reverse-ref relational join (`targetOf`): match hosts pointed to by any prod host's `primary` field!
      yen.aspects.is-primary = {
        at = at.all [
          yen.kinds.host
          (at.targetOf yen.kinds.host.fields.primary (at.under (yen.kinds.cluster.where { prod = true; })))
        ];
        roles = "primary";
      };

      # Forward-ref hop (`via`): match hosts whose `primary` is in the same prod cluster!
      yen.aspects.is-client = {
        at = at.via yen.kinds.host.fields.primary yen.kinds.host;
        roles = "client";
      };
    }
  );
in
{
  yen.page.selectors-at = {
    title = "Relational Selectors (`at`)";
    section = yen.section.guide;
    target = "docs/selectors-at.md";
    order = 30;
    summary = "Compose tree axes, forward refs (`via`), reverse joins (`targetOf`), and `at.rule` — all compiled to Datalog.";
    checks = {
      eval-ok = res.ok;
      db1-is-primary = res.out.roles.db1 == [ "primary" ];
      app1-is-client = res.out.roles.app1 == [ "client" ];
    };
    body = ''
      Every `at` selector compiles directly into Datalog rules evaluated by Yen's stratified semi-naive engine:

      - Tree axes: `at.parent`, `at.under`, `at.nearest`, `at.child`, `at.has`, `at.sibling`
      - Schema-checked field matchers: `yen.kinds.host.where { ... }`, `at.neq`, `at.gt`, `at.gte`, `at.lt`, `at.lte`, `at.oneOf`, `at.contains`, `at.nonEmpty`, `at.exists`, `at.isNull`, `at.matches`
      - Graph joins: `at.via FieldRef Sel` (forward ref hop), `at.targetOf FieldRef Sel` (indexed reverse-ref join), `at.self` (cross-axis root binding)
      - Arbitrary pure-Nix Datalog: `at.rule ({ S, ... }: ...)` and 1-ary `yen.relations.<name>`

      Because every selector runs in the same Datalog solver, `result.explain` gives exact derivation proofs for why every aspect activated or did not activate.
    '';
  };
}
