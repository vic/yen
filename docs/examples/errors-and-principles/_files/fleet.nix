{
  yen,
  types,
  reduce,
  ...
}:
{
  yen.kinds.host = {
    fields = {
      addr = types.str;
      backup = types.maybe yen.kinds.host;
    };
    sinks = {
      info = {
        reduce = reduce.one;
        into.out = { host, info, ... }: { hosts.${host.name} = info; };
      };
      # Declared and emitted to, with no consumer (`into` or `allowOrphan`):
      # produces a non-blocking `dead-sink` warning in `result.warnings`!
      unusedNotes.reduce = reduce.list;
    };
  };

  yen.kinds.root.spawns.host = _: yen.host;
  yen.host.web.addr = "192.0.2.10";

  yen.aspects.web-info = {
    at = yen.kinds.host;
    info = { host, ... }: host.addr;
    unusedNotes = "note";
  };
}
