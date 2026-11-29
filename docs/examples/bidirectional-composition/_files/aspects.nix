{
  yen,
  at,
  ...
}:
{
  # 1. Host publishes read-only `osConfig` facts downward to embedded users and standalone homes.
  yen.aspects.publish-host-info = {
    at = yen.kinds.host;
    osConfig =
      { host, ... }:
      {
        hostName = host.name;
        hasDocker = true;
      };
    on.home.osConfig =
      { host, ... }:
      {
        hostName = host.name;
        hasDocker = true;
      };
  };

  # 2. Embedded user requests Docker upward on NixOS AND configures her zsh alias.
  yen.aspects.user-docker = {
    at = yen.user.alice;
    nixos.virtualisation.docker.enable = true;
    hm.programs.zsh.shellAliases.d = "docker";
  };

  # 3. Shared profile runs on BOTH embedded `user` and standalone `home`, reading `osConfig`.
  yen.aspects.shell-env = {
    at = at.anyOf [
      yen.kinds.user
      yen.kinds.home
    ];
    hm =
      { osConfig, ... }:
      {
        home.sessionVariables.HOST_NAME = osConfig.hostName;
      };
  };

  # 4. Standalone `home` is walled (`wall = true`): any `nixos` emission is dropped at the boundary.
  yen.aspects.standalone-profile = {
    at = yen.kinds.home;
    nixos.services.openssh.settings.PermitRootLogin = "yes";
    hm.programs.git.enable = true;
  };
}
