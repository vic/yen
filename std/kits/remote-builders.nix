# Kit `remote-builders`: real Nix distributed builds wiring builders -> clients cleanly via `peers`.
{ types, ... }:
{
  yen.kits.remote-builders.roles = {
    builder = {
      min = 1;
      settings = {
        maxJobs = types.opt types.int 4;
        speedFactor = types.opt types.int 2;
        sshUser = types.opt types.str "nixbuild";
      };
      exports = {
        hostName = types.str;
        system = types.str;
        maxJobs = types.int;
        speedFactor = types.int;
        sshUser = types.str;
      };
      emit = { machine, settings, ... }: {
        exports = {
          hostName = machine.addr;
          system = machine.system.name;
          inherit (settings) maxJobs speedFactor sshUser;
        };
      };
      nixos = { settings, ... }: {
        users.users.${settings.sshUser}.isSystemUser = true;
        nix.settings.trusted-users = [ settings.sshUser ];
      };
    };
    client = {
      nixos = { peers, ... }: {
        nix = {
          distributedBuilds = true;
          buildMachines = map (bItem: {
            inherit (bItem.exports)
              hostName
              system
              maxJobs
              speedFactor
              sshUser
              ;
            protocol = "ssh-ng";
          }) peers.builder.all;
        };
      };
    };
  };
}
