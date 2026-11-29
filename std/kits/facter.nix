# Kit `facter`: attaches per-host `nixos-facter` hardware report JSON paths when present.
{ types, ... }:
let
  b = builtins;
in
{
  yen.kits.facter.roles.machine = {
    settings = {
      dir = types.path;
      strict = types.opt types.bool false;
    };
    errors =
      { machine, settings, ... }:
      if settings.strict && !(b.pathExists (settings.dir + "/${machine.name}.json")) then
        "facter report `${machine.name}.json` not found in configured directory"
      else
        [ ];
    nixos =
      { machine, settings, ... }:
      if b.pathExists (settings.dir + "/${machine.name}.json") then
        { hardware.facter.reportPath = settings.dir + "/${machine.name}.json"; }
      else
        { };
  };
}
