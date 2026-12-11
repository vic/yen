{
  yen,
  std,
  ...
}:
{
  imports = [ std.modules.all ];

  yen.user.alice.email = "alice@example.org";

  yen.host.laptop = {
    addr = "198.51.100.30";
    users = [ yen.user.alice ];
  };

  # Standalone Home Manager profile running on `laptop` (`home` uses `yen.cycle.block`).
  yen.home."alice@laptop" = {
    user = yen.user.alice;
    on = yen.host.laptop;
  };
}
