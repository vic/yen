# Verification: Practical CLI queries (`.#yen.explain`, `.#yen.impact`, `.#yen.declaredIn`) and rollout waves.
{
  yen,
  yenPkg,
  std,
  ...
}:
let
  d = yen.helpers.docs;
  res = yenPkg.eval {
    args = {
      inherit std;
    };
    modules = ./_files;
  };
  waves = res.ask.deployWaves { };
  cycles = res.ask.dependencyCycles { };
  webDeps = res.ask.hostDeps { host = "web"; };
  badHostQuery = res.ask.hostDeps { host = "wbe"; };
in
{
  yen.page.queries-and-graphs = {
    title = "Blast Radius, Explain & Rollout Waves";
    section = yen.section.datalog;
    target = "docs/queries-and-graphs.md";
    order = 30;
    summary = "Answer 'what breaks if I touch this host?', trace why any feature fired, and compute parallel deploy waves right from your shell.";
    checks = {
      eval-ok = res.ok;
      waves-in-dependency-order =
        waves == [
          [
            "pg"
            "redis"
          ]
          [ "api" ]
          [ "web" ]
        ];
      zero-cycles = cycles == [ ];
      explain-tracks-web-edge = (res.explain "web-edge" "host:web").active;
      params-coerced-string-to-inst-ref = webDeps == [ "api" ];
      params-rejected-typo-host =
        !badHostQuery.ok && (builtins.head badHostQuery.errors).code == "unknown-instance";
    };
    body = ''
      As a fleet grows, two practical questions come up before every rollout:
      - *"Why did `web` receive this firewall rule or service?"*
      - *"Which hosts depend on `pg`, and in what parallel order should CI deploy them?"*

      Yen answers both directly from your terminal using `.#yen` inspection attributes and named queries under `yen.queries`.

      ## 1. Model host dependencies once

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      ## 2. Add reusable queries (`yen.queries`)

      Use `yen.graphs.waves` to group hosts into parallel deployment waves (`pg` and `redis` first, then `api`, then `web`) and `yen.graphs.cycles` to catch circular dependencies:

      ${d.file ./_files/queries.nix "modules/queries.nix"}

      Run your stored queries from the terminal or CI (pipe `deployWaves` straight into `colmena`, `deploy-rs`, or a GitHub Actions matrix):

      ${d.sh ''
        nix eval --json .#yen.ask.deployWaves --apply 'f: f {}'
        nix eval --json .#yen.ask.dependencyCycles --apply 'f: f {}'
        nix eval --json .#yen.ask.hostDeps --apply 'f: f { host = "web"; }'
      ''}

      Notice `yen.queries.hostDeps` declares `params = { host = yen.kinds.host; ... };`: passing `{ host = "web"; }` validates parameter names/types, automatically coerces `"web"` into the checked `yen.host.web` reference, and fails closed with `unknown-instance` + spelling suggestions on typos like `"wbe"`.

      ${d.output "nix eval --json .#yen.ask.deployWaves + .#yen.ask.hostDeps" {
        deployWaves = waves;
        dependencyCycles = cycles;
        inherit webDeps;
      }}

      ## Built-in inspection commands on every `yen.mkFlake`

      ${d.table
        [ "Command" "What question it answers" ]
        [
          [
            "`nix eval .#yen.ok`"
            "Did every type check, sink merge, and fleet invariant pass?"
          ]
          [
            "`nix eval --json .#yen.errors`"
            "List all structured errors with file paths, error codes, and typo suggestions"
          ]
          [
            "`nix eval --json .#yen.check.violations`"
            "List every failed whole-fleet invariant and the offending host"
          ]
          [
            "`nix eval --json .#yen.active`"
            "List every active aspect on every host and user"
          ]
          [
            "`nix eval --json .#yen.explain --apply 'f: f \"web-edge\" \"host:web\"'`"
            "Prove why a specific aspect activated (or did not activate) on a host"
          ]
          [
            "`nix eval --json .#yen.impact`"
            "Reverse-reference blast radius: which hosts depend on a given host or aspect"
          ]
          [
            "`nix eval --json .#yen.declaredIn`"
            "Which `.nix` file declared every field, host, and aspect"
          ]
          [
            "`nix eval --json .#yen.inventory`"
            "Export the full fleet inventory as JSON with `yen.types.secret` fields redacted"
          ]
        ]
      }

      Graph helpers available under `yen.graphs`: `fromEdges`, `nodesOf`, `reverseGraph`, `reachFrom`, `cycles`, `topo`, `sccs`, and `waves`.

      Next, learn how to split reusable module libraries from personal host data in [Reusable Libraries vs Personal Fleets](/std/reusable-libraries/).
    '';
  };
}
