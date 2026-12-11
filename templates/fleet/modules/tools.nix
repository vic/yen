# OS and Home Manager features targeted via plain selectors and `access.nix` relations.
{
  yen,
  ...
}:
{
  yen.aspects.base-os = {
    at = yen.kinds.host;
    nixos =
      { host, lib, ... }:
      {
        # Replace with your generated hardware file (or use `std.kits.host-files`).
        # These defaults (the ones `nixos-generate-config` writes) keep the host evaluable;
        # `nodev` installs no bootloader to any disk.
        fileSystems."/" = lib.mkDefault {
          device = "/dev/disk/by-label/nixos";
          fsType = "ext4";
        };
        boot.loader.grub.devices = lib.mkDefault [ "nodev" ];
        networking.hostName = host.name;
        system.stateVersion = "25.05";
      };
  };

  yen.aspects.accounts = {
    at = yen.relations.hostUser;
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
        programs.git = {
          enable = true;
          settings.user.email = user.email;
        };
      };
  };

  yen.aspects.dev-tools = {
    at = yen.at.all [
      yen.relations.hostUser
      (yen.kinds.user.where { team = yen.team.dev; })
    ];
    hm.programs.neovim.enable = true;
  };

  yen.aspects.qa-tools = {
    at = yen.relations.devTester;
    invariant =
      { U }:
      {
        bad = U;
        message = "qa-tools requires tester = true";
        pos = [
          (yen.facts.has yen.aspects.qa-tools U)
          (yen.facts.user.tester U false)
        ];
      };
    nixos =
      { user, ... }:
      {
        users.users.${user.name}.extraGroups = [ "docker" ];
      };
    hm.programs.zsh.shellAliases.qa = "pytest";
  };
}
