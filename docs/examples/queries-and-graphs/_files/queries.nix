{ yen, ... }:
let
  b = builtins;
in
{
  # Stored query runnable via: nix eval --json .#yen.ask.deployWaves --apply 'f: f {}'
  yen.queries.deployWaves.answer =
    { result }:
    (edges: yen.graphs.waves (yen.graphs.fromEdges edges)) (
      b.concatMap (
        name:
        map (dep: {
          from = name;
          to = dep.name;
        }) result.data.host.${name}.after
      ) (b.attrNames result.data.host)
    );

  # Check for circular host dependencies before CI ever runs.
  yen.queries.dependencyCycles.answer =
    { result }:
    yen.graphs.cycles (
      yen.graphs.fromEdges (
        b.concatMap (
          name:
          map (dep: {
            from = name;
            to = dep.name;
          }) result.data.host.${name}.after
        ) (b.attrNames result.data.host)
      )
    );
}
