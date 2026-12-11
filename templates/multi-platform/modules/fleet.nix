# Multi-platform fleet powered by `std.modules.nixos` (NixOS + standalone Home Manager + macOS modules).
{
  inputs,
  yen,
  ...
}:
{
  imports = [ inputs.yen-std.modules.nixos ];

  yen.user.alice.email = "alice@example.org";

  yen.host.workstation = {
    system = yen.system.x86_64-linux;
    workstation = true;
    users = [ yen.user.alice ];
  };

  yen.mac.book = {
    system = yen.system.aarch64-darwin;
    workstation = true;
    users = [ yen.user.alice ];
  };

  # Standalone home (`yen.kinds.home.intercept` uses `yen.cycle.block` to stop OS sinks from leaking upward)
  yen.home."alice@workstation" = {
    user = yen.user.alice;
    on = yen.host.workstation;
    system = yen.system.x86_64-linux;
    graphical = true;
  };

  # Matches host, mac, and guest uniformly via `extends = yen.kinds.machine`!
  yen.aspects.common-os = {
    at = yen.kinds.machine;
    os =
      { machine, ... }:
      {
        networking.hostName = machine.name;
      };
  };

  yen.aspects.host-base = {
    at = yen.kinds.host;
    nixos =
      { lib, ... }:
      {
        fileSystems."/" = lib.mkDefault {
          device = "/dev/disk/by-label/nixos";
          fsType = "ext4";
        };
        boot.loader.grub.devices = lib.mkDefault [ "nodev" ];
        system.stateVersion = "25.05";
      };
  };

  yen.aspects.hm-base = {
    at = yen.kinds.user;
    hm.home.stateVersion = "25.05";
  };

  yen.aspects.linux-user-account = {
    at = yen.at.all [
      (yen.at.parent yen.kinds.linux)
      yen.kinds.user
    ];
    nixos =
      { user, ... }:
      {
        users.users.${user.name}.isNormalUser = true;
      };
  };

  yen.aspects.standalone-home-base = {
    at = yen.kinds.home;
    hm =
      { home, ... }:
      {
        home = {
          username = home.user.name;
          homeDirectory = "/home/${home.user.name}";
          stateVersion = "25.05";
        };
      };
  };

  # Nearest place selector works across hosts, macs, and standalone homes alike!
  yen.aspects.linux-only-hm = {
    at = yen.at.nearest yen.kinds.place (yen.kinds.place.where { system.linux = true; });
    hmLinux.programs.git.enable = true;
  };

  yen.aspects.darwin-only-hm = {
    at = yen.at.nearest yen.kinds.place (yen.kinds.place.where { system.darwin = true; });
    hmDarwin.programs.zsh.enable = true;
  };

  # `std.modules.nixos` emits `nixosConfigurations.workstation` and `homeConfigurations."alice@workstation"`
  # automatically when `nixpkgs` / `home-manager` inputs are present; export `darwinModules` for macOS too.
  yen.kinds.mac.sinks.darwin.into.out =
    { mac, darwin, ... }:
    {
      darwinModules.${mac.name} = darwin;
    };
}
