# Datalog: capacity planning with `sum`, `min`, `max` aggregates, graph queries, and a solver budget.
{
  yen,
  yenPkg,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  res = yenPkg.eval ./_files/cluster.nix;
  over = yenPkg.eval [
    ./_files/cluster.nix
    ./_files/_overcommit.nix
  ];
  cyclic = yenPkg.eval [
    ./_files/cluster.nix
    ./_files/_cycle.nix
  ];
  activeAt = a: b.filter (k: res.active.${a}.${k}) (b.attrNames res.active.${a});
  placed = {
    cpu-pinning = activeAt "cpu-pinning";
    long-drain = activeAt "long-drain";
    manual-reboot = activeAt "manual-reboot";
  };
  sorted = b.sort b.lessThan;
in
{
  yen.page.capacity-planning = {
    title = "Capacity Planning with Aggregates & Graphs";
    section = yen.section.datalog;
    target = "docs/capacity-planning.md";
    order = 25;
    summary = "Sum CPU requests per node, block overcommit, pick reboot and drain policies from per-node minimums and maximums, and compute stop order and blast radius.";
    checks = {
      eval-ok = res.ok && res.check.violations == [ ];
      aggregates-place-node-policies =
        placed == {
          cpu-pinning = [ "node:n2" ];
          long-drain = [ "node:n1" ];
          manual-reboot = [ "node:n1" ];
        };
      overcommit-is-a-violation =
        !over.ok
        &&
          map (v: {
            inherit (v) invariant at;
          }) over.check.violations == [
            {
              invariant = "fits-capacity";
              at = "node:n1";
            }
          ];
      stop-order-puts-dependents-first =
        res.ask.stopOrder { } == [
          "web"
          "batch"
          "api"
          "cache"
          "db"
        ];
      db-outage-reaches-its-dependents =
        sorted (res.ask.affectedBy { workload = "db"; }) == [
          "api"
          "batch"
          "db"
          "web"
        ]
        &&
          sorted (res.ask.workloads { }) == [
            "api"
            "batch"
            "cache"
            "db"
            "web"
          ];
      cycle-becomes-one-restart-group =
        cyclic.ask.restartGroups { } == [
          [ "db" ]
          [
            "api"
            "cache"
          ]
          [ "batch" ]
          [ "web" ]
        ];
      budget-stops-a-runaway-query =
        res.ask.waitsFor { budget = 100; } == {
          webWaitsForDb = true;
          errors = [ ];
        }
        && (res.ask.waitsFor { budget = 2; }).errors == [ "datalog-budget" ];
    };
    body = ''
      Five workloads run on two nodes.
      Each declares the CPU it requests, its replica count, how long it takes to drain, and which workloads it waits for.

      ${d.file ./_files/cluster.nix "modules/cluster.nix"}

      ## One number per node

      `yen.datalog.sum`, `min`, and `max` fold the facts of every workload on a node into one value: `load`, `fewestReplicas`, and `drainTime`.
      Rules then use the value like any other fact.
      `n2` carries `7000` millicores, so it gets CPU pinning; `n1` runs `db`, which drains in 600 seconds and has a single replica:

      ${d.output "where each node policy is active" placed}

      The invariant `fits-capacity` compares the sum with what the node has.
      Put one more workload on `n1` and the fleet fails before anything is scheduled:

      ${d.file ./_files/_overcommit.nix "modules/ml.nix"}

      ${d.output "nix eval --json .#yen.check.violations" (
        map (v: {
          inherit (v) invariant at;
        }) over.check.violations
      )}

      ## Order and blast radius from the `after` graph

      The stored queries build a graph from the `after` fields with `yen.graphs.fromEdges`.
      `yen.graphs.topo` gives the order to stop workloads, `yen.graphs.reverseGraph` with `yen.graphs.reachFrom` lists what an outage of `db` takes down, and `yen.graphs.nodesOf` lists every workload in the graph:

      ${d.output "nix eval .#yen.ask.{stopOrder,affectedBy,workloads}" {
        stopOrder = res.ask.stopOrder { };
        affectedByDb = res.ask.affectedBy { workload = "db"; };
        workloads = res.ask.workloads { };
      }}

      `yen.graphs.sccs` groups workloads that wait for each other.
      When `cache` starts to wait for `api`, the two must restart together:

      ${d.file ./_files/_cycle.nix "modules/cache-warmup.nix"}

      ${d.output "nix eval .#yen.ask.restartGroups" (cyclic.ask.restartGroups { })}

      ## A budget for ad hoc rules

      `yen.datalog.solveProgramWith { budget = n; }` stops after `n` derived rows and reports `datalog-budget` instead of running on.
      The same closure is complete with a budget of `100` and stopped at `2`:

      ${d.output "waitsFor with budget 100, then 2" {
        budget100 = res.ask.waitsFor { budget = 100; };
        budget2 = res.ask.waitsFor { budget = 2; };
      }}

      Next, see the rules behind these aggregates in [Relations & Rules](/datalog/relations-and-rules/).
    '';
  };
}
