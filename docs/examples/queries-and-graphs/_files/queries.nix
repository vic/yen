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
        }) result.inventory.host.${name}.after
      ) (b.attrNames result.inventory.host)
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
          }) result.inventory.host.${name}.after
        ) (b.attrNames result.inventory.host)
      )
    );

  # Typed query params: validates keys/types and coerces `"web"` -> `yen.host.web` InstRef!
  yen.queries.hostDeps = {
    params = {
      host = yen.kinds.host;
      includeSelf = yen.types.opt yen.types.bool false;
    };
    answer =
      {
        result,
        host,
        includeSelf,
        ...
      }:
      (if includeSelf then [ host.name ] else [ ])
      ++ map (dep: dep.name) result.inventory.host.${host.name}.after;
  };
}
