# Datalog: Pure-Nix Datalog (`yen.relations`, `at.rule`, recursion, aggregates) solving multi-hop SSH access.
{
  yen,
  yenPkg,
  datalog,
  ...
}:
let
  d = yen.helpers.docs;
  res = yenPkg.eval ./_files;

  aggRes =
    datalog.solveProgram { }
      [
        {
          head = [
            "hostCount"
            { var = "E"; }
            { var = "N"; }
          ];
          pos = [
            [
              "env"
              { var = "E"; }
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
                  "inEnv"
                  { var = "H"; }
                  { var = "E"; }
                ]
              ];
            })
          ];
        }
      ]
      [
        [
          "env"
          "prod"
        ]
        [
          "env"
          "dev"
        ]
        [
          "inEnv"
          "web1"
          "prod"
        ]
        [
          "inEnv"
          "web2"
          "prod"
        ]
        [
          "inEnv"
          "lab1"
          "dev"
        ]
      ];
in
{
  yen.page.relations-and-rules = {
    title = "Pure-Nix Datalog & Relations";
    section = yen.section.datalog;
    target = "docs/relations-and-rules.md";
    order = 10;
    summary = "Derive multi-hop SSH routes, transitive dependencies, and fleet counts with pure-Nix Datalog rules.";
    checks = {
      eval-ok = res.ok;
      laptop-reaches-vault-via-bastion =
        res.out.ssh.laptop.vaultAccess && res.out.ssh.laptop.proxyJump == "192.0.2.20";
      bastion-reaches-vault =
        res.out.ssh.bastion.vaultAccess && res.out.ssh.bastion.proxyJump == "192.0.2.30";
      kiosk-excluded = !(res.out.ssh ? kiosk);
      agg-prod-is-2 = aggRes.model.holds [
        "hostCount"
        "prod"
        2
      ];
    };
    body = ''
      Sometimes a host's config depends on a multi-hop relationship across your network.
      For example, `laptop` jumps through `bastion` to reach `vault`, while `kiosk` has no route at all.
      With Yen's ${d.tupu}-inspired Datalog, you write that reachability rule once in plain Nix — zero strings, zero hand-maintained host lists.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      ${d.file ./_files/relations.nix "modules/relations.nix"}

      Inspect the derived SSH config and verify the rules with `nix eval`:

      ${d.sh ''
        nix eval .#yen.ok
        nix eval .#ssh
      ''}

      ${d.output "nix eval .#ssh" res.out.ssh}

      ## What else you can express in pure-Nix Datalog

      - **Comparisons in `when`:** filter rules with fluent predicates like `R.lt 2` or `E1.neq E2` (`eq`, `neq`, `lt`, `lte`, `gt`, `gte`, `matches`, `hasInfix`, `nonEmpty`).
      - **Fleet aggregates:** count hosts per region, sum RAM across a cluster, or check min/max replicas with `yen.datalog.{count,sum,min,max}`.
      - **Safe cyclic negation:** conflicting mutual rules never infinite-loop. Inspect ambiguous scopes with `nix eval --json .#yen.undefined` while builds stay blocked.

      Next, write fleet-wide verification rules in [Invariants, Proofs & Certificates](/datalog/invariants-and-proofs/).
    '';
  };
}
