{
  yen,
  types,
  reduce,
  ...
}:
{
  # Ref-typed hardware & form kinds (never strings)
  yen.kinds.form = { };
  yen.form.laptop = { };
  yen.form.server = { };
  yen.form.desktop = { };

  yen.kinds.arch = { };
  yen.arch.x86_64 = { };
  yen.arch.aarch64 = { };

  yen.kinds.host = {
    fields = {
      form = yen.kinds.form;
      arch = types.opt yen.kinds.arch yen.arch.x86_64;
      gui = types.opt types.bool false;
    };
    sinks.features = {
      reduce = reduce.set;
      into.out =
        { host, features, ... }:
        {
          hosts.${host.name} = features;
        };
    };
  };

  yen.kinds.root.spawns.host = _: yen.host;

  yen.host.thinkpad = {
    form = yen.form.laptop;
    gui = true;
  };
  yen.host.tower = {
    form = yen.form.desktop;
    gui = true;
  };
  yen.host.pi = {
    form = yen.form.server;
    arch = yen.arch.aarch64;
  };
}
