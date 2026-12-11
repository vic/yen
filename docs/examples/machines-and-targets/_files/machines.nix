{
  yen,
  std,
  ...
}:
{
  imports = [ std.modules.all ];

  yen.user.alice.email = "alice@example.org";

  yen.host.workstation = {
    system = yen.system.x86_64-linux;
    addr = "198.51.100.10";
    users = [ yen.user.alice ];
  };

  yen.mac.book = {
    system = yen.system.aarch64-darwin;
    addr = "198.51.100.20";
    users = [ yen.user.alice ];
  };

  # Standalone walled Home Manager profile on `workstation`.
  yen.home."alice@workstation" = {
    user = yen.user.alice;
    on = yen.host.workstation;
  };

  # Shared across Linux (`host`) AND macOS (`mac`) via `os`.
  yen.aspects.common-os = {
    at = yen.kinds.machine;
    os =
      { machine, ... }:
      {
        networking.hostName = machine.name;
      };
  };

  # Linux-only kernel option.
  yen.aspects.linux-only = {
    at = yen.kinds.host;
    nixos.boot.loader.systemd-boot.enable = true;
  };

  # macOS-only Homebrew option.
  yen.aspects.mac-only = {
    at = yen.kinds.mac;
    darwin.homebrew.enable = true;
  };

  # Standalone Home Manager profile (`home.intercept` uses `yen.cycle.block` to keep OS sinks out).
  yen.aspects.standalone-git = {
    at = yen.kinds.home;
    hm.programs.git.enable = true;
  };
}
