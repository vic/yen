{ yen, ... }:
let
  b = builtins;
in
{
  # 1. Upward flow: user asks its parent host to enable Docker
  yen.aspects.vic-needs-docker = {
    at = yen.user.vic;
    services = "docker";
  };

  # 2. Downward reaction: user reads parent host's reduced `services` sink
  yen.aspects.docker-alias = {
    at = yen.kinds.user;
    hm =
      { sinks, ... }:
      if b.elem "docker" sinks.services then { programs.zsh.shellAliases.d = "docker"; } else { };
  };

  # 3. Wall boundary: standalone home configures Git, and cannot leak PermitRootLogin to `dev`
  yen.aspects.standalone-home = {
    at = yen.kinds.home;
    hm.programs.git.enable = true;
    nixos.services.openssh.settings.PermitRootLogin = "yes";
  };
}
