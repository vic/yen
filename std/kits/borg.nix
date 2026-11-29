# Kit `borg`: generic BorgBackup server/client wiring (zero forced sshd, zero surprise paths or encryption).
{ types, ... }:
let
  b = builtins;
in
{
  yen.kits.borg.roles = {
    server = {
      min = 1;
      max = 1;
      settings = {
        user = types.opt types.str "borg";
        baseDir = types.opt types.str "/srv/borg";
        authorizedKeys = types.opt (types.listOf types.str) [ ];
        persist = types.opt types.bool true;
      };
      exports = {
        repo = types.str;
        addr = types.str;
      };
      errors =
        { machine, ... }:
        if machine.addr == null then
          "borg server `${machine.name}` requires `addr` to export repository endpoints"
        else
          [ ];
      emit =
        { machine, settings, ... }:
        {
          exports = {
            repo = "${settings.user}@${
              if machine.addr != null then machine.addr else machine.name
            }:${settings.baseDir}";
            addr = if machine.addr != null then machine.addr else machine.name;
          };
        };
      persist =
        { settings, ... }:
        if settings.persist then { directories = [ settings.baseDir ]; } else { };
      nixos =
        { settings, peers, ... }:
        {
          services.borgbackup.repos = b.listToAttrs (
            map (c: {
              name = c.scope.name;
              value = {
                path = "${settings.baseDir}/${c.scope.name}";
                inherit (settings) user;
              }
              // (if settings.authorizedKeys != [ ] then { inherit (settings) authorizedKeys; } else { });
            }) peers.client.all
          );
        };
    };
    client = {
      settings = {
        paths = types.opt (types.listOf types.str) [ ];
        startAt = types.maybe types.str;
        compression = types.maybe types.str;
        encryption = types.maybe types.attrs;
      };
      nixos =
        {
          machine,
          settings,
          assembly,
          peers,
          ...
        }:
        {
          services.borgbackup.jobs.${assembly.name} = {
            repo = "${peers.server.one.exports.repo}/${machine.name}";
            inherit (settings) paths;
          }
          // (if settings.startAt != null then { inherit (settings) startAt; } else { })
          // (if settings.compression != null then { inherit (settings) compression; } else { })
          // (if settings.encryption != null then { inherit (settings) encryption; } else { });
        };
    };
  };
}
