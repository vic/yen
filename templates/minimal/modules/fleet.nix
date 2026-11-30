{
  inputs,
  yen,
  ...
}:
let
  std = inputs.yen-std;
in
{
  imports = [ std.modules.all ];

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
        # Import your generated hardware file here (or use `std.kits.host-files`):
        # imports = [ ./_hardware/${host.name}.nix ];
        # Until then, these defaults (the ones `nixos-generate-config` writes) keep the host evaluable.
        # `nodev` installs no bootloader to any disk; your hardware file overrides both.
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
        home.username = user.name;
        home.homeDirectory = "/home/${user.name}";
        home.stateVersion = "25.05";
      };
  };

  yen.kinds.user.sinks.hm.intoParent.nixos = std.lib.hmIntoHost {
    from = yen.kinds.user.sinks.hm;
  };

  yen.kinds.host.sinks.nixos.into.out = std.lib.nixos {
    from = yen.kinds.host.sinks.nixos;
    builder = inputs.nixpkgs.lib.nixosSystem;
  };

  yen.aspects.hm-module = {
    at = yen.kinds.host.where {
      users = yen.at.nonEmpty;
    };
    nixos = inputs.home-manager.nixosModules.home-manager;
  };
}
