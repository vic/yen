{ yen, ... }:
{
  yen.host.web = {
    env = yen.env.prod;
    order = -1;
    disk.data = {
      device = "/dev/disk/by-label/data";
      fsType = "xfs";
    };
  };
  yen.host.lab.env = yen.env.dev;

  # `alice` gets an account on every production host automatically
  yen.user.alice.hosts = yen.kinds.host.where { env = yen.env.prod; };

  yen.aspects.mount-disk = {
    at = yen.kinds.host.disk;
    nixos =
      { disk, ... }:
      {
        fileSystems."/mnt/${disk.name}" = {
          inherit (disk) device fsType;
        };
      };
  };

  yen.aspects.define-user = {
    at = yen.kinds.user;
    nixos =
      { user, ... }:
      {
        users.users.${user.name} = {
          isNormalUser = true;
          inherit (user) shell;
        };
      };
  };
}
