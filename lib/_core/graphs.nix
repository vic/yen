# Graph algorithms: reachability, deterministic Kosaraju SCCs, cycles, topological sort, waves.
self:
let
  b = builtins;
  h = self._core.helpers;

  fromEdges = edges: b.mapAttrs (_: es: h.uniq (map (e: e.to) es)) (b.groupBy (e: e.from) edges);

  nodesOf = g: b.attrNames g ++ h.uniq (b.filter (n: !(g ? ${n})) (b.concatLists (b.attrValues g)));

  reverseGraph =
    g:
    h.genAttrs (nodesOf g) (_: [ ])
    // b.mapAttrs (_: es: h.uniq (map (e: e.from) es)) (
      b.groupBy (e: e.to) (
        b.concatLists (
          h.mapAttrsToList (
            u: vs:
            map (v: {
              from = u;
              to = v;
            }) vs
          ) g
        )
      )
    );

  reachFrom =
    g: start:
    map (x: x.key) (
      b.genericClosure {
        startSet = map (n: { key = n; }) (h.toList start);
        operator = n: map (k: { key = k; }) (g.${n.key} or [ ]);
      }
    );

  finishNode = node: st: {
    active = b.removeAttrs st.active [ node ];
    done = st.done // {
      ${node} = true;
    };
    order = [ node ] ++ st.order;
    stack = b.genList (b.elemAt st.stack) (b.length st.stack - 1);
    inherit (st) cycles;
  };

  # The DFS path from where `node` was entered, closed back on `node`.
  loopFrom =
    stack: node: if b.head stack == node then stack ++ [ node ] else loopFrom (b.tail stack) node;

  dfsVisit =
    g: st: node:
    if st.done ? ${node} then
      st
    else if st.active ? ${node} then
      st // { cycles = st.cycles ++ [ (loopFrom st.stack node) ]; }
    else
      finishNode node (
        b.foldl' (dfsVisit g) (
          st
          // {
            active = st.active // {
              ${node} = true;
            };
            stack = st.stack ++ [ node ];
          }
        ) (g.${node} or [ ])
      );

  analyze =
    g:
    b.foldl' (dfsVisit g) {
      active = { };
      done = { };
      order = [ ];
      stack = [ ];
      cycles = [ ];
    } (nodesOf g);

  cycles = g: (analyze g).cycles;
  topo = g: (analyze g).order;

  # Kosaraju strongly connected components in reverse topological order (dependencies first).
  collectComp =
    rg: st: node:
    if st.seen ? ${node} then
      st
    else
      b.foldl' (collectComp rg) {
        seen = st.seen // {
          ${node} = true;
        };
        comp = st.comp ++ [ node ];
      } (rg.${node} or [ ]);

  sccStep =
    rg: st: node:
    if st.seen ? ${node} then
      st
    else
      (res: {
        inherit (res) seen;
        comps = st.comps ++ [ (b.sort b.lessThan res.comp) ];
      })
        (
          collectComp rg {
            inherit (st) seen;
            comp = [ ];
          } node
        );

  sccsWith =
    rg: ord:
    h.reverse
      (b.foldl' (sccStep rg) {
        seen = { };
        comps = [ ];
      } ord).comps;

  # If edge u -> v means "u depends on v", Kosaraju on g / rg returns components
  # ordered so dependencies come strictly BEFORE dependents.
  # Without a cycle every node is its own component.
  sccs =
    g:
    (
      a: if a.cycles == [ ] then map (n: [ n ]) (h.reverse a.order) else sccsWith (reverseGraph g) a.order
    )
      (analyze g);

  waveStepWith =
    g: remaining: next:
    if remaining == { } then
      [ ]
    else if next == [ ] then
      [ (h.names remaining) ]
    else
      [ next ] ++ wavesFrom g (b.removeAttrs remaining next);

  wavesFrom =
    g: remaining:
    waveStepWith g remaining (
      b.filter (n: b.all (d: !(remaining ? ${d})) (g.${n} or [ ])) (h.names remaining)
    );

  waves = g: wavesFrom g (h.keySet (nodesOf g));
in
{
  inherit
    analyze
    fromEdges
    nodesOf
    reverseGraph
    reachFrom
    cycles
    topo
    sccs
    waves
    ;
}
