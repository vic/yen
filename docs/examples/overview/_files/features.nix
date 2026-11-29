{ yen, ... }:
{
  # Every host gets SSH and its hostname.
  yen.aspects.base-ssh = {
    at = yen.kinds.host;
    nixos =
      { host, ... }:
      {
        networking.hostName = host.name;
        services.openssh.enable = true;
      };
  };

  # One feature configures NixOS, Home Manager, and unfree together.
  yen.aspects.workstation-dev = {
    at = yen.kinds.host.where { workstation = true; };
    nixos = {
      hardware.bluetooth.enable = true;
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
