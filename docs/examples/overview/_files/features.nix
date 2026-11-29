{ yen, ... }:
{
  # One feature configures NixOS, Home Manager, and unfree together.
  yen.aspects.dev-laptop = {
    at = yen.host.laptop;
    nixos =
      { host, ... }:
      {
        networking.hostName = host.name;
        virtualisation.docker.enable = true;
      };
    on.user = {
      unfree = [ "vscode" ];
      hm = {
        programs.git.enable = true;
        programs.zsh.shellAliases.d = "docker";
      };
    };
  };
}
