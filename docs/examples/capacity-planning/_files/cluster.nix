# A small cluster: workloads placed on nodes, with start-order dependencies between workloads.
{ yen, ... }:
let
  b = builtins;
  # `after` edges as a graph: workload -> the workloads it waits for.
  dependencyGraph =
    data:
    yen.graphs.fromEdges (
      b.concatMap (
        w:
        map (dep: {
          from = w;
          to = dep.name;
        }) data.workload.${w}.after
      ) (b.attrNames data.workload)
    );
in
{
  yen.kinds.node.fields.millicores = yen.types.int;
  yen.kinds.workload.fields = {
    on = yen.kinds.node;
    millicores = yen.types.int;
    replicas = yen.types.opt yen.types.int 2;
    drainSeconds = yen.types.opt yen.types.int 30;
    after = yen.types.opt (yen.types.listOf yen.kinds.workload) [ ];
  };
  yen.kinds.root.spawns = {
    node = _: yen.node;
    workload = _: yen.workload;
  };

  yen.node.n1.millicores = 4000;
  yen.node.n2.millicores = 8000;

  yen.workload.db = {
    on = yen.node.n1;
    millicores = 2000;
    replicas = 1;
    drainSeconds = 600;
  };
  yen.workload.cache = {
    on = yen.node.n1;
    millicores = 1000;
  };
  yen.workload.api = {
    on = yen.node.n2;
    millicores = 3000;
    after = [
      yen.workload.db
      yen.workload.cache
    ];
  };
  yen.workload.web = {
    on = yen.node.n2;
    millicores = 2500;
    after = [ yen.workload.api ];
  };
  yen.workload.batch = {
    on = yen.node.n2;
    millicores = 1500;
    after = [ yen.workload.db ];
  };

  # Per-node aggregates over the workloads placed on it.
  yen.relations.load =
    {
      N,
      L,
      W,
      M,
    }:
    {
      head = yen.relations.load N L;
      pos = [ (yen.facts.kind yen.kinds.node N) ];
      aggs = [
        (yen.datalog.sum {
          out = L;
          expr = M;
          pos = [
            (yen.facts.workload.on W N)
            (yen.facts.workload.millicores W M)
          ];
        })
      ];
    };
  yen.relations.drainTime =
    {
      N,
      T,
      W,
      S,
    }:
    {
      head = yen.relations.drainTime N T;
      pos = [ (yen.facts.kind yen.kinds.node N) ];
      aggs = [
        (yen.datalog.max {
          out = T;
          expr = S;
          pos = [
            (yen.facts.workload.on W N)
            (yen.facts.workload.drainSeconds W S)
          ];
        })
      ];
    };
  yen.relations.fewestReplicas =
    {
      N,
      R,
      W,
      C,
    }:
    {
      head = yen.relations.fewestReplicas N R;
      pos = [ (yen.facts.kind yen.kinds.node N) ];
      aggs = [
        (yen.datalog.min {
          out = R;
          expr = C;
          pos = [
            (yen.facts.workload.on W N)
            (yen.facts.workload.replicas W C)
          ];
        })
      ];
    };

  # The sum of requests on a node never exceeds what it has.
  yen.invariants.fits-capacity =
    {
      N,
      L,
      C,
    }:
    {
      bad = N;
      pos = [
        (yen.relations.load N L)
        (yen.facts.node.millicores N C)
      ];
      when = [ (L.gt C) ];
    };

  # Nodes that are nearly full get CPU pinning.
  yen.aspects.cpu-pinning.at = yen.at.rule (
    {
      S,
      L,
    }:
    {
      scope = S;
      pos = [ (yen.relations.load S L) ];
      when = [ (L.gte 6000) ];
    }
  );
  # A node is drained as slowly as its slowest workload.
  yen.aspects.long-drain.at = yen.at.rule (
    {
      S,
      T,
    }:
    {
      scope = S;
      pos = [ (yen.relations.drainTime S T) ];
      when = [ (T.gte 300) ];
    }
  );
  # A node that runs a single-replica workload is never rebooted automatically.
  yen.aspects.manual-reboot.at = yen.at.rule (
    { S }:
    {
      scope = S;
      pos = [ (yen.relations.fewestReplicas S 1) ];
    }
  );

  # Stop order and blast radius, from the `after` graph.
  # `topo` lists a workload before the ones it waits for, which is the order to stop them.
  yen.queries.stopOrder.answer = { result }: yen.graphs.topo (dependencyGraph result.inventory);
  yen.queries.affectedBy.answer =
    { result, workload }:
    yen.graphs.reachFrom (yen.graphs.reverseGraph (dependencyGraph result.inventory)) workload;
  yen.queries.workloads.answer = { result }: yen.graphs.nodesOf (dependencyGraph result.inventory);
  yen.queries.restartGroups.answer = { result }: yen.graphs.sccs (dependencyGraph result.inventory);

  # An ad hoc closure over `after`, with a derivation budget so a mistake cannot run away.
  yen.relations.waits = [ ];
  yen.relations.waitsFor = [ ];
  yen.queries.waitsFor.answer =
    { result, budget }:
    (solved: {
      webWaitsForDb = solved.model.holds (yen.relations.waitsFor yen.workload.web yen.workload.db);
      errors = map (e: e.code) solved.errors;
    })
      (
        yen.datalog.solveProgramWith { inherit budget; }
          [
            (
              { X, Y }:
              {
                head = yen.relations.waitsFor X Y;
                pos = [ (yen.relations.waits X Y) ];
              }
            )
            (
              {
                X,
                Y,
                Z,
              }:
              {
                head = yen.relations.waitsFor X Z;
                pos = [
                  (yen.relations.waitsFor X Y)
                  (yen.relations.waits Y Z)
                ];
              }
            )
          ]
          (
            b.concatMap (
              w:
              map (
                dep: yen.relations.waits yen.workload.${w} yen.workload.${dep.name}
              ) result.inventory.workload.${w}.after
            ) (b.attrNames result.inventory.workload)
          )
      );
}
