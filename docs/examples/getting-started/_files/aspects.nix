{ yen, ... }:
{
  yen.aspects.ssh = {
    at = yen.kinds.host;
    nixos =
      { host, ... }:
      {
        networking.hostName = host.name;
        services.openssh.enable = true;
      };
  };

  yen.aspects.alice-home = {
    at = yen.user.alice;
    nixos.users.users.alice.isNormalUser = true;
    hm =
      { user, ... }:
      {
        programs.git = {
          enable = true;
          userEmail = user.email;
        };
      };
  };
}
