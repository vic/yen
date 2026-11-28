{
  yen,
  types,
  reduce,
  ...
}:
{
  # Ref-typed hardware & form kinds (never string tags)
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
    sinks.nixos = {
      reduce = reduce.merge;
      into.out =
        { host, nixos, ... }:
        {
          nixos.${host.name} = nixos;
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
