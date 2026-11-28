{ yen, ... }:
let
  b = builtins;
in
{
  # Stored query runnable via `nix eval --json .#yen.ask.deployWaves --apply 'f: f {}'`
  yen.queries.deployWaves.answer =
    { result }:
    (edges: yen.lib.graphs.waves (yen.lib.graphs.fromEdges edges)) (
      b.concatMap (
        name:
        map (dep: {
          from = name;
          to = dep.__inst.name;
        }) result.data.service.${name}.after
      ) (b.attrNames result.data.service)
    );

  yen.queries.portsOf.answer =
    { result, service }:
    result.reduced.ports."service:${service.name}" or [ ];
}
