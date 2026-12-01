# Production hosts must not boot without a hardware report or a disk layout.
{ yen, ... }:
{
  yen.assemblies.prod-hardware = yen.kits.facter {
    machine = {
      at = yen.host.rack2;
      settings = {
        dir = ./_machines/facter;
        strict = true;
      };
    };
  };
  yen.assemblies.prod-disks = yen.kits.disko {
    machine = {
      at = yen.host.rack2;
      settings = {
        dir = ./_machines/disko;
        strict = true;
      };
    };
  };
}
