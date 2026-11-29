{
  yen,
  std,
  types,
  ...
}:
{
  imports = [ std.modules.all ];

  # Checked hardware & form-factor refs (zero string typos).
  yen.kinds.form = { };
  yen.form = {
    laptop = { };
    desktop = { };
    server = { };
  };

  yen.kinds.gpu = { };
  yen.gpu = {
    nvidia = { };
    intel = { };
  };

  yen.kinds.host.fields = {
    form = types.opt yen.kinds.form yen.form.server;
    gpu = types.maybe yen.kinds.gpu;
  };

  yen.host.thinkpad = {
    form = yen.form.laptop;
    gpu = yen.gpu.intel;
  };
  yen.host.rig = {
    form = yen.form.desktop;
    gpu = yen.gpu.nvidia;
  };
  yen.host.nas = {
    form = yen.form.server;
    addr = "198.51.100.10";
  };
}
