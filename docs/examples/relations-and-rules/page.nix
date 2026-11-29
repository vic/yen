# Verification: Multi-hop derived relations (`yen.relations`), `at.rule`, and aggregates (`count`/`sum`).
{
  yen,
  yenPkg,
  std,
  datalog,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  res = yenPkg.eval {
    args = {
      inherit std;
    };
    modules = [
      ./_files
      d.stdOut
    ];
  };

  # Aggregate check: count machines per cluster directly in pure-Nix Datalog.
  aggSolved =
    datalog.solveProgram { }
      [
        {
          head = [
            "cluster_size"
            { var = "C"; }
            { var = "N"; }
          ];
          pos = [
            [
              "cluster"
              { var = "C"; }
            ]
          ];
          neg = [ ];
          aggs = [
            (datalog.count {
              out = {
                var = "N";
              };
              pos = [
                [
                  "in_cluster"
                  { var = "H"; }
                  { var = "C"; }
                ]
              ];
            })
          ];
        }
      ]
      [
        [
          "cluster"
          "eu"
        ]
        [
          "cluster"
          "us"
        ]
        [
          "in_cluster"
          "api-1"
          "eu"
        ]
        [
          "in_cluster"
          "api-2"
          "eu"
        ]
        [
          "in_cluster"
          "db-1"
          "us"
        ]
      ];
in
{
  yen.page.relations-and-rules = {
    title = "Derived Topology & Multi-Hop Rules";
    section = yen.section.datalog;
    target = "docs/relations-and-rules.md";
    order = 20;
    summary = "Derive multi-hop SSH jump paths, network reachability, and counts in pure Nix without hand-coded recursion.";
    checks = {
      eval-ok = res.ok;
      laptop-reached-vault-through-bastion =
        res.out.nixos.laptop.programs.ssh.extraConfig == "Host vault\n  ForwardAgent no"
        && res.out.nixos.laptop.environment.variables.SSH_JUMP_HOST == "198.51.100.20";
      bastion-reached-vault-directly =
        res.out.nixos.bastion.programs.ssh.extraConfig == "Host vault\n  ForwardAgent no"
        && res.out.nixos.bastion.environment.variables.SSH_JUMP_HOST == "198.51.100.30";
      isolated-got-nothing = !(res.out.nixos ? isolated);
      aggregates-count-worked = b.elem [
        "cluster_size"
        "eu"
        2
      ] aggSolved.model.true;
    };
    body = ''
      Writing recursive graph walks by hand in Nix is easy to get wrong — one cycle turns `nix eval` into an infinite recursion stack overflow.

      With `yen.relations`, you declare multi-hop rules in pure Nix using Yen's ${d.tupu}-inspired Datalog solver.
      It computes transitive reachability deterministically, terminates cleanly even on cyclic graphs, and lets any aspect target the derived relation directly with `at = yen.relations.<name>`.

      ## Multi-hop SSH bastion reachability

      Here `laptop` jumps through `bastion` to reach `vault`, while `isolated` has no route at all:

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      Two short rules derive `reaches` (transitive closure over `jumpVia`) and `canReachVault`.
      Both `bastion` (one hop) and `laptop` (two hops) receive the Vault SSH configuration automatically, while `isolated` gets nothing.

      ${d.file ./_files/relations.nix "modules/relations.nix"}

      Inspect the generated NixOS config:

      ${d.output "nix eval .#nixos" res.out.nixos}

      ## Counting and summing across your fleet (`datalog.count`, `sum`, `min`, `max`)

      Need to verify minimum cluster sizes or total RAM across a group?
      `yen.lib.datalog` ships built-in aggregates (`count`, `sum`, `min`, `max`) that run inside the same pure-Nix solver:

      ${d.nix ''
        aggs = [
          (datalog.count {
            out = { var = "N"; };
            pos = [ [ "in_cluster" { var = "H"; } { var = "C"; } ] ];
          })
        ];
      ''}

      ${d.output "cluster_size aggregate results" (
        b.filter (a: b.head a == "cluster_size") aggSolved.model.true
      )}

      Next, answer "what breaks if I touch this host?" and plan parallel rollout waves in [Blast Radius, Explain & Rollout Waves](/datalog/queries-and-graphs/).
    '';
  };
}
