{
  yen,
  types,
  reduce,
  ...
}:
{
  # 1. Kinds declare typed fields, sinks, and child spawns
  yen.kinds.office = {
    fields.city = types.str;
    spawns.machine = yen.lib.pointing yen.kinds.machine.fields.office yen.machine;
  };

  yen.kinds.machine = {
    fields.office = yen.kinds.office;
    sinks.packages = {
      reduce = reduce.set;
      into.out =
        { machine, packages, ... }:
        {
          inventory.${machine.name} = packages;
        };
    };
  };

  yen.kinds.root.spawns.office = _: yen.office;

  # 2. Instances hold your concrete data
  yen.office.berlin.city = "Berlin";
  yen.machine.studio.office = yen.office.berlin;
  yen.machine.reception.office = yen.office.berlin;
}
