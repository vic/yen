# Trust floor enforcement over structured edge aspect keys (never regex-parses origin strings!).
# Works identically for single-file and multi-file aspects.
yen:
let
  b = builtins;

  trustOf =
    labels: edge:
    if edge.isForward or false then
      999999
    else if labels == { } then
      0
    else if labels ? ${edge.aspect} then
      labels.${edge.aspect}.trust or 0
    else
      0;

  below =
    labels: edges: minTrust:
    b.filter (e: !(e.isForward or false) && trustOf labels e < minTrust) edges;

  check =
    result: minTrust:
    (bad: {
      ok = bad == [ ];
      violations = map (e: {
        inherit (e)
          from
          to
          sink
          aspect
          origin
          ;
        trust = trustOf result.labels e;
        required = minTrust;
      }) bad;
    })
      (below result.labels result.graph.edges minTrust);
in
{
  inherit trustOf below check;
}
