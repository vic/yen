{
  yen,
  std,
  ...
}:
{
  imports = [ std.modules.all ];

  yen.host.web = {
    addr = "198.51.100.20";
  };
}
