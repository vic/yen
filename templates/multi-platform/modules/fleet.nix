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

  # Standalone walled home (`yen.kinds.home.wall = true` blocks OS leaks)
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

  # Nearest place selector works across hosts, macs, and standalone homes alike!
  yen.aspects.linux-only-hm = {
    at = yen.at.nearest yen.kinds.place (yen.kinds.place.where { system.linux = true; });
    hmLinux = {
      programs.git.enable = true;
    };
  };

  yen.aspects.darwin-only-hm = {
    at = yen.at.nearest yen.kinds.place (yen.kinds.place.where { system.darwin = true; });
    hmDarwin = {
      programs.zsh.enable = true;
    };
  };

  yen.kinds.host.sinks.nixos.into.out =
    { host, nixos, ... }:
    {
      nixosModules.${host.name} = nixos;
    };

  yen.kinds.mac.sinks.darwin.into.out =
    { mac, darwin, ... }:
    {
      darwinModules.${mac.name} = darwin;
    };

  yen.kinds.home.sinks.hm.into.out =
    { home, hm, ... }:
    {
      homeModules.${home.name} = hm;
    };
}
