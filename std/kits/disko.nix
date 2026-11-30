# Kit `disko`: layout-agnostic Disko wiring — imports each host's own disko file without imposing any disk or filesystem layout.
{ yen, ... }:
let
  b = builtins;
in
{
  yen.kits.disko.roles.machine = {
    settings = {
      dir = yen.types.maybe yen.types.path;
      file = yen.types.maybe yen.types.path;
      diskoModule = yen.types.maybe yen.types.any;
      strict = yen.types.opt yen.types.bool false;
    };
    errors =
      { machine, settings, ... }:
      (
        target:
        if settings.strict && (target == null || !(b.pathExists target)) then
          "disko config for `${machine.name}` not found"
        else
          [ ]
      )
        (
          if settings.file != null then
            settings.file
          else if settings.dir != null then
            settings.dir + "/${machine.name}.nix"
          else
            null
        );
    nixos =
      { machine, settings, ... }:
      (
        target:
        (mods: if mods == [ ] then { } else { imports = mods; }) (
          (if settings.diskoModule != null then [ settings.diskoModule ] else [ ])
          ++ (if target != null && b.pathExists target then [ target ] else [ ])
        )
      )
        (
          if settings.file != null then
            settings.file
          else if settings.dir != null then
            settings.dir + "/${machine.name}.nix"
          else
            null
        );
  };
}
