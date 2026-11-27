# Guide: Fleet-wide Datalog invariants (`yen.invariants`), fail-closed `out`, and proofs (`why`).
{
  yen,
  yenPkg,
  ...
}:
let
  b = builtins;

  schema =
    {
      yen,
      types,
      reduce,
      ...
    }:
    {
      yen.kinds.env = { };
      yen.env.prod = { };
      yen.env.dev = { };

      yen.kinds.host = {
        fields.env = yen.kinds.env;
        sinks.ports = {
          reduce = reduce.set;
          into.out =
            { host, ports, ... }:
            {
              ports.${host.name} = ports;
            };
        };
      };
      yen.kinds.root.spawns.host = _: yen.host;

      yen.aspects.debug = {
        at = yen.kinds.host.where { env = yen.env.dev; };
        ports = 9229;
      };

      yen.invariants.no-debug-in-prod =
        { H }:
        {
          bad = H;
          pos = [
            (yen.facts.host.env H yen.env.prod)
            (yen.facts.has yen.aspects.debug H)
          ];
        };
    };

  goodFleet = yenPkg.eval [
    schema
    (
      { yen, ... }:
      {
        yen.host.api.env = yen.env.prod;
        yen.host.sandbox.env = yen.env.dev;
      }
    )
  ];

  badFleet = yenPkg.eval [
    schema
    (
      { yen, ... }:
      {
        yen.host.api = {
          env = yen.env.prod;
          use = [ yen.aspects.debug ];
        };
      }
    )
  ];
in
{
  yen.page.invariants-datalog = {
    title = "Datalog Invariants & Proofs";
    section = yen.section.guide;
    target = "docs/invariants-datalog.md";
    order = 130;
    summary = "Enforce fail-closed fleet policies in pure-Nix Datalog with zero cost when unused.";
    checks = {
      good-fleet-ok = goodFleet.ok && goodFleet.check.violations == [ ];
      bad-fleet-caught =
        !badFleet.ok
        && b.length badFleet.check.violations == 1
        && (b.head badFleet.check.violations).invariant == "no-debug-in-prod";
    };
    body = ''
      Write fleet-wide invariants in pure Nix under `yen.invariants.<name>`.
      Each invariant is a Datalog rule binding `bad` to violating scopes or nodes:

      ```nix
      yen.invariants.no-debug-in-prod =
        { H }:
        {
          bad = H;
          pos = [
            (yen.facts.host.env H yen.env.prod)
            (yen.facts.has yen.aspects.debug H)
          ];
        };
      ```

      - Fleets with no invariants incur **zero Datalog invariant evaluation overhead**.
      - Any violation flips `result.ok` to `false` and blocks `result.out` and `result.flake` (fail-closed).
    '';
  };
}
