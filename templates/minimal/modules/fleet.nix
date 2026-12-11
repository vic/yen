# Zero-boilerplate NixOS + embedded Home Manager fleet powered by `std.modules.nixos`.
{
  inputs,
  yen,
  ...
}:
{
  imports = [ inputs.yen-std.modules.nixos ];

  yen.user.alice = {
    email = "alice@example.org";
    groups = [ "wheel" ];
  };

  yen.host.laptop = {
    system = yen.system.x86_64-linux;
    workstation = true;
    owner = yen.user.alice;
    users = [ yen.user.alice ];
  };

  yen.aspects.base-os = {
    at = yen.kinds.host;
    nixos =
      { host, lib, ... }:
      {
        # Replace with your generated hardware file (or use `std.kits.host-files`).
        fileSystems."/" = lib.mkDefault {
          device = "/dev/disk/by-label/nixos";
          fsType = "ext4";
        };
        boot.loader.grub.devices = lib.mkDefault [ "nodev" ];
        networking.hostName = host.name;
        system.stateVersion = "25.05";
      };
  };

  yen.aspects.user-accounts = {
    at = yen.kinds.user;
    nixos =
      { user, ... }:
      {
        users.users.${user.name} = {
          isNormalUser = true;
          extraGroups = user.groups;
        };
      };
    hm =
      { user, ... }:
      {
        home = {
          username = user.name;
          homeDirectory = "/home/${user.name}";
          stateVersion = "25.05";
        };
      };
  };
}
