# Datalog: Result query surface, stored `yen.queries` (`result.ask`), `result.impact`, and `yen.graphs`.
{
  yen,
  yenPkg,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  res = yenPkg.eval ./_files;
  waves = res.ask.deployWaves { };
  apiPorts = res.ask.portsOf { service.name = "api"; };
  apiImpact = res.impact "service:api";
in
{
  yen.page.queries-and-graphs = {
    title = "Queries, Stored Queries & Graphs";
    section = yen.section.datalog;
    target = "docs/queries-and-graphs.md";
    order = 30;
    summary = "Inspect evaluated fleets with `result.*`, define reusable `yen.queries` (`result.ask`), and compute deploy waves with `yen.graphs`.";
    checks = {
      eval-ok = res.ok;
      waves-correct =
        waves == [
          [
            "cache"
            "db"
          ]
          [ "api" ]
          [ "web" ]
        ];
      stored-ports = apiPorts == [ 8080 ];
      impact-reaches-root = b.elem "root" apiImpact.reached;
    };
    body = ''
      `yen.eval` returns a lazy result attrset you can inspect directly from Nix, scripts, or CI checks:

      - **`result.ok`, `result.errors`, `result.warnings`, `result.check`** — health status, error records, and invariant verdicts.
      - **`result.out`, `result.flake`, `result.reduced`, `result.targets`** — reduced outputs and per-target modules.
      - **`result.scopes`, `result.data`, `result.schema`, `result.facts`, `result.declaredIn`** — redacted fleet structure and source provenance.
      - **`result.active`, `result.explain`, `result.graph`, `result.impact`** — active aspects, proof trees, routed sink edges, tree reads, and downstream blast radius.

      ## Stored queries (`yen.queries` & `result.ask`) and graphs (`yen.graphs`)

      Register named questions under `yen.queries.<name>` and call them via `result.ask.<name> params`.
      Here, `deployWaves` turns `service.after` refs into parallel deployment waves using `yen.graphs.waves`:

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      ${d.file ./_files/queries.nix "modules/queries.nix"}

      Calling `result.ask` and `result.impact` returns:

      ${d.value {
        deployWaves = waves;
        inherit apiPorts;
        impactFromApi = apiImpact.reached;
      }}

      `yen.graphs` also provides `fromEdges`, `nodesOf`, `reverseGraph`, `reachFrom`, `topo`, `sccs`, and `cycles`.
      Next, package multi-host protocols in [Kits, Parts & Assemblies](/std/kits-and-assemblies/).
    '';
  };
}
