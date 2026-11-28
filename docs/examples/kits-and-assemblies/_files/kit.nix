{
  yen,
  types,
  reduce,
  ...
}:
{
  yen.kinds.host = {
    fields.addr = types.str;
    sinks.jobs = {
      reduce = reduce.merge;
      into.out =
        { host, jobs, ... }:
        {
          jobs.${host.name} = jobs;
        };
    };
  };

  yen.kinds.root.spawns.host = _: yen.host;

  # A reusable backup kit with typed role settings, bounds, and server exports
  yen.kits.backup.roles = {
    server = {
      min = 1;
      max = 1;
      exports.target = types.str;
      emit =
        { host, ... }:
        {
          exports.target = host.addr;
        };
    };
    client = {
      min = 1;
      settings.schedule = types.opt types.str "02:00";
      jobs =
        {
          assembly,
          peers,
          settings,
          ...
        }:
        {
          ${assembly.name} = {
            server = peers.server.one.exports.target;
            inherit (settings) schedule;
          };
        };
    };
  };
}
