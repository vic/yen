{
  yen,
  std,
  ...
}:
{
  imports = [ std.modules.all ];

  yen.user.alice.email = "alice@example.org";

  yen.host.laptop = {
    workstation = true;
    users = [ yen.user.alice ];
  };
}
