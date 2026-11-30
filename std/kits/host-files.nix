# Kit `host-files`: automatically imports existing per-host Nix files (such as hardware-configuration.nix) with zero boilerplate.
{ yen, ... }:
let
  b = builtins;
in
{
  yen.kits.host-files.roles.machine = {
    settings = {
      dir = yen.types.path;
      files = yen.types.opt (yen.types.listOf yen.types.str) [ "hardware-configuration.nix" ];
    };
    nixos =
      { machine, settings, ... }:
      (found: if found == [ ] then { } else { imports = found; }) (
        b.filter b.pathExists (map (f: settings.dir + "/${machine.name}/${f}") settings.files)
      );
  };
}
