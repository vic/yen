{ yen, ... }:
{
  yen.host.web = {
    env = yen.env.prod;
    disk.data = {
      device = "/dev/disk/by-label/data";
      fsType = "xfs";
    };
  };
  yen.host.lab.env = yen.env.dev;

  # Alice gets an account on every production host automatically.
  yen.operator.alice.hosts = yen.kinds.host.where { env = yen.env.prod; };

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

  yen.aspects.define-operator = {
    at = yen.kinds.operator;
    nixos =
      { operator, ... }:
      {
        users.users.${operator.name} = {
          isNormalUser = true;
          extraGroups = operator.groups;
        };
      };
  };
}
