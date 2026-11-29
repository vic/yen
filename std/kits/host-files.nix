# Kit `host-files`: automatically imports existing per-host Nix files (such as hardware-configuration.nix) with zero boilerplate.
{ types, ... }:
let
  b = builtins;
in
{
  yen.kits.host-files.roles.machine = {
    settings = {
      dir = types.path;
      files = types.opt (types.listOf types.str) [ "hardware-configuration.nix" ];
    };
    nixos =
      { machine, settings, ... }:
      (found: if found == [ ] then { } else { imports = found; }) (
        b.filter b.pathExists (map (f: settings.dir + "/${machine.name}/${f}") settings.files)
      );
  };
}
