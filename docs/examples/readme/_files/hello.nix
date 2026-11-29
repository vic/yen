{
  yen,
  std,
  at,
  types,
  ...
}:
{
  imports = [ std.modules.all ];

  # Add one fleet link (`db`) to the standard `host` schema.
  yen.kinds.host.fields.db = types.maybe yen.kinds.host;

  yen.user.alice.email = "alice@example.org";

  yen.host.pg.addr = "198.51.100.10";

  yen.host.web = {
    addr = "198.51.100.20";
    users = [ yen.user.alice ];
    db = yen.host.pg;
  };

  # Pointing `web.db = yen.host.pg` turns on PostgreSQL and port 5432 on `pg`.
  yen.aspects.postgres = {
    at = at.targetOf yen.kinds.host.fields.db at.any;
    nixos.services.postgresql.enable = true;
    firewall.tcp = [ 5432 ];
  };

  # One feature configures Docker on NixOS and Alice's shell alias in Home Manager.
  yen.aspects.dev-docker = {
    at = yen.host.web;
    nixos.virtualisation.docker.enable = true;
    on.user.hm.programs.zsh.shellAliases.d = "docker";
  };
}
