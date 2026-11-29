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
    };
    body = ''
      When a custom NixOS repo reaches ten hosts, two questions eat hours of debugging:
      - *"Why did `web` get this firewall rule or service?"*
      - *"What else breaks if I change `pg`, and in what order should CI deploy these hosts?"*

      Yen answers both right from your terminal using `.#yen` inspection attributes and named queries under `yen.queries`.

      ## 1. Model host dependencies once

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      ## 2. Add reusable queries (`yen.queries`)

      Use `yen.lib.graphs.waves` to group hosts into parallel deployment waves (`pg` and `redis` first, then `api`, then `web`) and `yen.lib.graphs.cycles` to catch circular dependencies:

      ${d.file ./_files/queries.nix "modules/queries.nix"}

      Run your stored queries from the terminal or CI (pipe `deployWaves` straight into `colmena`, `deploy-rs`, or a GitHub Actions matrix):

      ${d.sh ''
        nix eval --json .#yen.ask.deployWaves --apply 'f: f {}'
        nix eval --json .#yen.ask.dependencyCycles --apply 'f: f {}'
      ''}

      ${d.output "nix eval --json .#yen.ask.deployWaves" {
        deployWaves = waves;
        dependencyCycles = cycles;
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
            "Export the full fleet inventory as JSON with `types.secret` fields redacted"
          ]
        ]
      }

      Graph helpers available under `yen.lib.graphs`: `fromEdges`, `nodesOf`, `reverseGraph`, `reachFrom`, `cycles`, `topo`, `sccs`, and `waves`.

      Next, learn how to split reusable module libraries from personal host data in [Reusable Libraries vs Personal Fleets](/std/reusable-libraries/).
    '';
  };
}
