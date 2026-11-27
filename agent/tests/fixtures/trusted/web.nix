# Trusted part of multi-file aspect `web` (trust 5).
{ yen, reduce, ... }:
{
  yen.labels = {
    "trusted/".trust = 5;
    "agent/".trust = 1;
  };
  yen.kinds.root.spawns.host = _: yen.host;
  yen.kinds.host.sinks.ports = {
    reduce = reduce.set;
    into.out = { host, ports, ... }: { ports.${host.name} = ports; };
  };
  yen.host.box = { };
  yen.aspects.web = {
    at = yen.host.box;
    ports = 80;
  };
}
