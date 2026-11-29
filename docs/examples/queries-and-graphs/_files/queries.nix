{ yen, ... }:
let
  b = builtins;
in
{
  # Stored query runnable via: nix eval --json .#yen.ask.deployWaves --apply 'f: f {}'
  yen.queries.deployWaves.answer =
    { result }:
    (edges: yen.lib.graphs.waves (yen.lib.graphs.fromEdges edges)) (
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
    yen.lib.graphs.cycles (
      yen.lib.graphs.fromEdges (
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
