{ yen, ... }:
{
  yen.user.alice.email = "alice@example.org";

  yen.host.workstation = {
    system = yen.system.x86_64-linux;
    addr = "192.0.2.10";
    users = [ yen.user.alice ];
  };

  yen.mac.book = {
    system = yen.system.aarch64-darwin;
    users = [ yen.user.alice ];
  };

  yen.home."alice@workstation" = {
    user = yen.user.alice;
    on = yen.host.workstation;
    system = yen.system.x86_64-linux;
  };

  # Shared across BOTH NixOS `host` and Darwin `mac` via `extends = yen.kinds.machine`
  yen.aspects.common-os = {
    at = yen.kinds.machine;
    os.time.timeZone = "UTC";
  };

  # Shared across embedded `user` and walled standalone `home`
  yen.aspects.alice-hm = {
    at = yen.kinds.home;
    hm.programs.git.enable = true;
    # Blocked cleanly at `home.wall` so it never leaks to `workstation`
    nixos.services.openssh.enable = true;
  };

  yen.kinds.host.sinks.nixos.into.out =
    { host, nixos, ... }:
    {
      nixosCount.${host.name} = builtins.length nixos;
    };
  yen.kinds.mac.sinks.darwin.into.out =
    { mac, darwin, ... }:
    {
      darwinCount.${mac.name} = builtins.length darwin;
    };
  yen.kinds.home.sinks.hm.into.out =
    { home, hm, ... }:
    {
      homeCount.${home.name} = builtins.length hm;
    };
}
