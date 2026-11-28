{
  yen,
  types,
  reduce,
  ...
}:
{
  yen.kinds.node = {
    fields.peer = types.maybe yen.kinds.node;
    sinks.marks = {
      reduce = reduce.set;
      into.out =
        { node, marks, ... }:
        {
          marks.${node.name} = marks;
        };
    };
  };

  yen.kinds.root.spawns.node = _: yen.node;

  yen.node.a.peer = yen.node.b;
  yen.node.b.peer = yen.node.c;
  yen.node.c = { };
  yen.node.isolated = { };
}
