# Kit `remote-builders`: cross-platform (NixOS + Darwin) distributed Nix builds via `peers`.
{ yen, ... }:
{
  yen.kits.remote-builders.roles = {
    builder = {
      min = 1;
      settings = {
        maxJobs = yen.types.opt yen.types.int 4;
        speedFactor = yen.types.opt yen.types.int 2;
        sshUser = yen.types.opt yen.types.str "nixbuild";
        authorizedKeys = yen.types.opt (yen.types.listOf yen.types.str) [ ];
        supportedFeatures = yen.types.opt (yen.types.listOf yen.types.str) [ ];
      };
      exports = {
        hostName = yen.types.str;
        system = yen.types.str;
        maxJobs = yen.types.int;
        speedFactor = yen.types.int;
        sshUser = yen.types.str;
        supportedFeatures = yen.types.listOf yen.types.str;
      };
      errors =
        { machine, ... }:
        if machine.addr == null then "remote builder `${machine.name}` requires `addr`" else [ ];
      emit =
        { machine, settings, ... }:
        {
          exports = {
            hostName = if machine.addr != null then machine.addr else machine.name;
            system = machine.system.name;
            inherit (settings)
              maxJobs
              speedFactor
              sshUser
              supportedFeatures
              ;
          };
        };
      nixos =
        { settings, lib, ... }:
        {
          users.groups.${settings.sshUser} = { };
          users.users.${settings.sshUser} = {
            isSystemUser = true;
            group = settings.sshUser;
            useDefaultShell = lib.mkDefault true;
          }
          // (
            if settings.authorizedKeys != [ ] then
              { openssh.authorizedKeys.keys = settings.authorizedKeys; }
            else
              { }
          );
          nix.settings.trusted-users = [ settings.sshUser ];
        };
    };
    client = {
      settings = {
        protocol = yen.types.maybe yen.types.str;
        sshKey = yen.types.maybe yen.types.str;
      };
      # Emits to `os` so both NixOS hosts AND macOS (`nix-darwin`) machines can use remote builders.
      os =
        {
          settings,
          peers,
          lib,
          ...
        }:
        {
          nix = {
            distributedBuilds = lib.mkDefault true;
            buildMachines = map (
              bItem:
              {
                inherit (bItem.exports)
                  hostName
                  system
                  maxJobs
                  speedFactor
                  sshUser
                  ;
              }
              // (
                if bItem.exports.supportedFeatures != [ ] then
                  { supportedFeatures = bItem.exports.supportedFeatures; }
                else
                  { }
              )
              // (if settings.protocol != null then { protocol = settings.protocol; } else { })
              // (if settings.sshKey != null then { sshKey = settings.sshKey; } else { })
            ) peers.builder.all;
          };
        };
    };
  };
}
