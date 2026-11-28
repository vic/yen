{
  yen,
  at,
  ...
}:
{
  # Recursive transitive reachability written in pure Nix (zero strings)
  yen.relations.reaches = [
    (
      { X, Y }:
      {
        head = yen.relations.reaches X Y;
        pos = [ (yen.facts.node.peer X Y) ];
      }
    )
    (
      {
        X,
        Y,
        Z,
      }:
      {
        head = yen.relations.reaches X Z;
        pos = [
          (yen.relations.reaches X Y)
          (yen.facts.node.peer Y Z)
        ];
      }
    )
  ];

  # Any 1-ary derived relation works directly as an aspect's `at` selector
  yen.relations.canReachC =
    { S }:
    {
      head = yen.relations.canReachC S;
      pos = [ (yen.relations.reaches S yen.node.c) ];
    };

  yen.aspects.routed = {
    at = yen.relations.canReachC;
    marks = "reaches-c";
  };

  # Inline Datalog rule directly on an aspect with `at.rule`
  yen.aspects.direct-peer = {
    at = at.rule (
      { S, Y }:
      {
        pos = [ (yen.facts.node.peer S Y) ];
      }
    );
    marks = "has-peer";
  };
}
