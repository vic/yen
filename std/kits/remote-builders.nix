# Kit `remote-builders`: cross-platform (NixOS + Darwin) distributed Nix builds via `peers`.
{ types, ... }:
{
  yen.kits.remote-builders.roles = {
    builder = {
      min = 1;
      settings = {
        maxJobs = types.opt types.int 4;
        speedFactor = types.opt types.int 2;
        sshUser = types.opt types.str "nixbuild";
        authorizedKeys = types.opt (types.listOf types.str) [ ];
        supportedFeatures = types.opt (types.listOf types.str) [ ];
      };
      exports = {
        hostName = types.str;
        system = types.str;
        maxJobs = types.int;
        speedFactor = types.int;
        sshUser = types.str;
        supportedFeatures = types.listOf types.str;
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
        protocol = types.opt types.str "ssh-ng";
        sshKey = types.maybe types.str;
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
                inherit (settings) protocol;
              }
              // (
                if bItem.exports.supportedFeatures != [ ] then
                  { inherit (bItem.exports) supportedFeatures; }
                else
                  { }
              )
              // (if settings.sshKey != null then { inherit (settings) sshKey; } else { })
            ) peers.builder.all;
          };
        };
    };
  };
}
