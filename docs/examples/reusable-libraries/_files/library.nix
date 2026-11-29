{
  yen,
  std,
  types,
  ...
}:
{
  imports = [ std.modules.all ];

  # Reusable library modules contain ZERO personal hostnames, usernames, or SSH keys.

  # 1. Default baseline feature (consumers can opt out per host with `drop`).
  yen.aspects.lib-ssh = {
    at = yen.kinds.host;
    settings.port = types.opt types.port 22;
    nixos =
      { settings, ... }:
      {
        services.openssh = {
          enable = true;
          ports = [ settings.port ];
        };
      };
  };

  # 2. Opt-in capability feature (no `at`: activates only where a consumer adds `use`).
  yen.aspects.lib-dev-rust = {
    hm.programs.cargo.enable = true;
    nixos.environment.variables.CARGO_INCREMENTAL = "1";
  };

  # 3. Baseline shell config consumers can drop or extend.
  yen.aspects.lib-shell-defaults = {
    at = yen.kinds.user;
    hm.programs.zsh.enable = true;
  };
}
