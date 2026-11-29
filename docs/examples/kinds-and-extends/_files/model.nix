{
  yen,
  std,
  types,
  ...
}:
{
  imports = [ std.modules.all ];

  # Ref-typed enum kinds: typos fail at eval time instead of silently doing nothing.
  yen.kinds.gpu = { };
  yen.gpu = {
    nvidia = { };
    amd = { };
    apple = { };
  };

  # Attach `gpu` to `machine`, so both `host` (Linux) and `mac` (macOS) inherit it.
  yen.kinds.machine.fields.gpu = types.maybe yen.kinds.gpu;
}
