# Kit `facter`: attaches per-host `nixos-facter` hardware report JSON paths when present.
{ types, ... }:
let
  b = builtins;
in
{
  yen.kits.facter.roles.machine = {
    settings.dir = types.path;
    nixos =
      { machine, settings, ... }:
      if b.pathExists (settings.dir + "/${machine.name}.json") then
        { hardware.facter.reportPath = settings.dir + "/${machine.name}.json"; }
      else
        { };
  };
}
