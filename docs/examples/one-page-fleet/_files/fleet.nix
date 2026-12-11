{
  yen,
  std,
  ...
}:
{
  imports = [ std.modules.nixos ];

  # Checked environment refs (zero string typos).
  yen.kinds.env = { };
  yen.env.prod = { };
  yen.env.staging = { };

  # Extend standard `host` with just two fleet-specific fields.
  yen.kinds.host.fields = {
    env = yen.types.opt yen.kinds.env yen.env.prod;
    db = yen.types.maybe yen.kinds.host;
  };

  yen.host.pg = {
    env = yen.env.prod;
    addr = "198.51.100.10";
  };

  yen.host.web = {
    env = yen.env.prod;
    addr = "198.51.100.20";
    db = yen.host.pg;
  };
}
