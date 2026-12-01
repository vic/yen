# Bring up rack1 and rack2: each kit reads per-machine files from one directory you choose.
{
  yen,
  std,
  ...
}:
{
  imports = [
    std.modules.all
    std.kits.facter
    std.kits.disko
    std.kits.host-files
    std.kits.dotfiles
  ];

  yen.user.ana = { };
  yen.host.rack1 = {
    system = yen.system.x86_64-linux;
    users = [ yen.user.ana ];
  };
  # rack2 is still in its box: no hardware report, no disk layout, no generated config yet.
  yen.host.rack2.system = yen.system.x86_64-linux;

  # `<dir>/<host>.json` becomes `hardware.facter.reportPath` when the file exists.
  yen.assemblies.hardware = yen.kits.facter {
    machine = {
      at = [
        yen.host.rack1
        yen.host.rack2
      ];
      settings.dir = ./_machines/facter;
    };
  };

  # `<dir>/<host>.nix` is imported as the disk layout of that host.
  yen.assemblies.disks = yen.kits.disko {
    machine = {
      at = [
        yen.host.rack1
        yen.host.rack2
      ];
      settings.dir = ./_machines/disko;
    };
  };

  # `<dir>/<host>/hardware-configuration.nix` is imported as-is.
  yen.assemblies.generated = yen.kits.host-files {
    machine = {
      at = [
        yen.host.rack1
        yen.host.rack2
      ];
      settings.dir = ./_machines/hosts;
    };
  };

  # Ana's dotfiles come from the repo; every declared file must exist under `root`.
  yen.assemblies.ana-dots = yen.kits.dotfiles {
    user = {
      at = yen.user.ana;
      settings.root = ./_dots;
    };
  };
  yen.aspects.ana-git = {
    at = yen.user.ana;
    dots.".config/git/config" = "git/config";
  };
}
