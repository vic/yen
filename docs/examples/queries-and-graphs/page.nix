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
    summary = "Verify and query any Yen flake from the CLI via `.#yen`, define reusable `yen.queries`, and compute deploy waves with `yen.graphs`.";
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
      Every flake created with `yen.mkFlake` automatically exposes a `.#yen` inspection handle alongside your build outputs.
      Without flakes, `default.nix` (`yen.eval ./modules`) exposes the exact same attributes directly with `nix eval --json -f default.nix <attr>`.

      ## Everyday CLI verification and query commands

      ${d.sh ''
        # 1. Verify fleet health, errors, warnings, and invariants (CI gate)
        nix eval .#yen.ok
        nix eval --json .#yen.errors
        nix eval --json .#yen.warnings
        nix eval --json .#yen.check.violations

        # 2. Inspect topology, facts, provenance, and active aspects
        nix eval --json .#yen.scopes --apply 'map (s: s.id)'
        nix eval --json .#yen.facts
        nix eval --json .#yen.declaredIn
        nix eval --json .#yen.active
        nix eval --json .#yen.graph

        # 3. Explain why an aspect fired or check downstream blast radius
        nix eval --json .#yen.explain --apply 'f: f "my-aspect" "host:web"'
        nix eval --json .#yen.impact --apply 'f: f "service:api"'
      ''}

      ## Stored queries (`yen.queries`) and deploy waves (`yen.graphs`)

      Register reusable fleet questions under `yen.queries.<name>` and run them from the CLI via `.#yen.ask.<name>`.
      Here, `deployWaves` turns `service.after` refs into parallel deployment waves using `yen.graphs.waves`:

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      ${d.file ./_files/queries.nix "modules/queries.nix"}

      Run your stored queries and blast-radius check directly from your terminal:

      ${d.sh ''
        nix eval --json .#yen.ask.deployWaves --apply 'f: f {}'
        nix eval --json .#yen.ask.portsOf --apply 'f: f { service.name = "api"; }'
        nix eval --json .#yen.impact --apply 'f: f "service:api"'
      ''}

      ${d.output "nix eval --json .#yen.ask.* + .#yen.impact" {
        deployWaves = waves;
        inherit apiPorts;
        impactFromApi = apiImpact.reached;
      }}

      `yen.graphs` also provides `fromEdges`, `nodesOf`, `reverseGraph`, `reachFrom`, `topo`, `sccs`, and `cycles`.
      Next, package multi-host protocols in [Kits, Parts & Assemblies](/std/kits-and-assemblies/).
    '';
  };
}
