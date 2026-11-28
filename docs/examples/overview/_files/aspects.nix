{ yen, ... }:
{
  # 3. Aspects attach real NixOS and Home Manager config where `at` holds
  yen.aspects.base = {
    at = yen.kinds.host;
    nixos =
      { host, ... }:
      {
        networking.hostName = host.name;
        services.openssh.enable = true;
      };
  };

  yen.aspects.workstation = {
    at = yen.host.laptop;
    nixos.hardware.bluetooth.enable = true;
    on.user.hm = {
      programs.git.enable = true;
      programs.neovim.enable = true;
    };
  };
}
