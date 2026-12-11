# Pure-Nix Yen fleet (zero flake required): showcases `std.modules.all`, `yen.cycle.block`, and sinks.
{
  std,
  yen,
  ...
}:
let
  b = builtins;
in
{
  imports = [ std.modules.all ];

  yen.user.alice.email = "alice@example.org";

  yen.host.box = {
    system = yen.system.x86_64-linux;
    users = [ yen.user.alice ];
  };

  # Standalone home: `std.modules.machines` sets `yen.kinds.home.intercept` with `yen.cycle.block`
  # so OS sinks (`nixos`, `os`, ...) cannot leak upward to `box`, while `hm` and `out` stay intact.
  yen.home."alice@box" = {
    user = yen.user.alice;
    on = yen.host.box;
  };

  yen.aspects.home-tools = {
    at = yen.kinds.home;
    hm.programs.git.enable = true;
    # Stopped cleanly at the `home` boundary by `yen.cycle.block`:
    nixos.services.evilLeak = true;
  };

  yen.aspects.firewall-ssh = {
    at = yen.kinds.host;
    firewall.tcp = [ 22 ];
  };

  yen.kinds.host.sinks.firewall.into.out =
    { host, firewall, ... }:
    {
      ports.${host.name} = b.concatMap (r: r.tcp or [ ]) firewall;
    };
}
