# The fleet: root spawns hosts, and `admin` takes exactly one element.
{
  yen,
  reduce,
  ...
}:
{
  yen.kinds.root.spawns.host = _: yen.host;
  yen.kinds.host.sinks.admin.reduce = reduce.one;
  yen.host.web = { };
}
