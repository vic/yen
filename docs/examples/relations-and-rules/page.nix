# Verification: Multi-hop derived relations (`yen.relations`), `yen.at.rule`, and aggregates (`count`/`sum`).
{
  yen,
  yenPkg,
  std,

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
      aggregates-count-worked =
        b.filter (n: (res.out.nixos.${n}.environment.variables or { }) ? REACH_COUNT) (
          b.attrNames res.out.nixos
        ) == [ "laptop" ];
    };
    body = ''
      `yen.relations` lets you express multi-hop graph queries — like SSH bastion reachability or team access rules — declaratively in pure Nix using Yen's ${d.tupu}-inspired Datalog solver.
      Keeping relations in their own semantic file (`modules/access.nix` or `modules/routing.nix`) separates topology logic cleanly from NixOS options, terminates deterministically even on cyclic graphs, and plugs straight into `at = yen.relations.<name>`.

      ## Multi-hop SSH bastion reachability

      Here `laptop` jumps through `bastion` to reach `vault`, while `isolated` has no route at all:

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      Two short rules derive `reaches` (transitive closure over `jumpVia`) and `canReachVault`.
      Both `bastion` (one hop) and `laptop` (two hops) receive the Vault SSH configuration automatically, while `isolated` gets nothing.

      ${d.file ./_files/relations.nix "modules/relations.nix"}

      Inspect the generated NixOS config:

      ${d.output "nix eval .#nixos" res.out.nixos}

      ## Counting and summing across your fleet (`yen.datalog.count`, `sum`, `min`, `max`)

      Need to verify minimum cluster sizes or total RAM across a group?
      `datalog` ships aggregates (`count`, `sum`, `min`, `max`) that run inside the same pure-Nix solver.
      In `modules/relations.nix` above, `reachCount` counts the hosts each host reaches, and `two-hops` selects the hosts that reach exactly two.
      Only `laptop` reaches two hosts (`bastion` and `vault`), so only `laptop` gets `REACH_COUNT`.

      Next, answer "what breaks if I touch this host?" and plan parallel rollout waves in [Blast Radius, Explain & Rollout Waves](/datalog/queries-and-graphs/).
    '';
  };
}
