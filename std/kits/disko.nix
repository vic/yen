# Kit `disko`: real Disko declarative disk layout module on matched machines.
{ types, ... }:
{
  yen.kits.disko.roles.machine = {
    settings = {
      device = types.opt types.str "/dev/nvme0n1";
      fsType = types.opt types.str "btrfs";
    };
    nixos = { settings, ... }: {
      disko.devices.disk.main = {
        inherit (settings) device;
        type = "disk";
        content = {
          type = "gpt";
          partitions = {
            esp = {
              size = "512M";
              type = "EF00";
              content = {
                type = "filesystem";
                format = "vfat";
                mountpoint = "/boot";
              };
            };
            root = {
              size = "100%";
              content = {
                type = "filesystem";
                format = settings.fsType;
                mountpoint = "/";
              };
            };
          };
        };
      };
    };
  };
}
