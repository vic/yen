{
  yen,
  std,
  ...
}:
{
  imports = [ std.modules.all ];

  # 1. Declare your existing user and hosts as typed data.
  yen.user.alice = {
    email = "alice@example.org";
    groups = [ "wheel" ];
  };

  yen.host.laptop = {
    system = yen.system.x86_64-linux;
    workstation = true;
    users = [ yen.user.alice ];
  };

  # Adding a second host later immediately inherits `base-os` and `ssh`!
  yen.host.server = {
    system = yen.system.x86_64-linux;
    users = [ yen.user.alice ];
  };

  # 2. The exact NixOS options moved out of `configuration.nix`:
  yen.aspects.base-os = {
    at = yen.kinds.host;
    firewall.tcp = [ 22 ];
    nixos =
      { host, pkgs, ... }:
      {
        networking.hostName = host.name;
        time.timeZone = "UTC";
        services.openssh.enable = true;
        environment.systemPackages = [
          pkgs.git
          pkgs.curl
        ];
        system.stateVersion = "25.05";
      };
  };

  yen.aspects.alice-user = {
    at = yen.user.alice;
    nixos =
      { user, ... }:
      {
        users.users.${user.name} = {
          isNormalUser = true;
          extraGroups = user.groups;
        };
      };
  };

  # Convert collected `firewall` sink rules into `networking.firewall.allowedTCPPorts`.
  yen.kinds.host.sinks.firewall.into.nixos = std.lib.firewallModule {
    from = yen.kinds.machine.sinks.firewall;
  };
}
