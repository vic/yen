{
  yen,
  std,
  ...
}:
{
  imports = [ std.modules.all ];

  yen.user.alice.email = "alice@example.org";

  yen.host.laptop = {
    addr = "198.51.100.10";
    users = [ yen.user.alice ];
  };

  # Standalone Home Manager profile isolated via `yen.cycle.block` in `std.modules.machines`.
  yen.home."alice@laptop" = {
    user = yen.user.alice;
    on = yen.host.laptop;
  };
}
