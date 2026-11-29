{
  yen,
  std,
  ...
}:
{
  imports = [ std.modules.all ];

  yen.user.alice.email = "alice@example.org";

  yen.host.desk = {
    workstation = true;
    users = [ yen.user.alice ];
  };

  # Standalone walled Home Manager profile on `desk`.
  yen.home."alice@desk" = {
    user = yen.user.alice;
    on = yen.host.desk;
  };
}
