{
  yen,
  at,
  types,
  reduce,
  ...
}:
{
  yen.kinds.env = { };
  yen.env.prod = { };
  yen.env.dev = { };

  yen.kinds.host = {
    fields.env = yen.kinds.env;
    # Spawn users whose `hosts` selector matches this host
    spawns.user = yen.lib.matching yen.kinds.user.fields.hosts yen.user;
    # Nested kind: declared inside `host`, referenced as `yen.kinds.host.disk`
    kinds.disk.fields.sizeGb = types.int;
    sinks.notes = {
      reduce = reduce.list;
      into.out =
        { host, notes, ... }:
        {
          notes.${host.name} = notes;
        };
    };
  };

  yen.kinds.user.fields.hosts = types.opt types.selector at.none;
  yen.kinds.root.spawns.host = _: yen.host;
}
