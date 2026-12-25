# Kit `borg`: generic BorgBackup server/client wiring (zero forced sshd, zero surprise paths or encryption).
{ yen, ... }:
let
  b = builtins;
in
{
  yen.kits.borg.roles = {
    server = {
      min = 1;
      max = 1;
      settings = {
        user = yen.types.opt yen.types.str "borg";
        baseDir = yen.types.opt yen.types.str "/srv/borg";
        authorizedKeys = yen.types.opt (yen.types.listOf yen.types.str) [ ];
        persist = yen.types.opt yen.types.bool true;
      };
      exports = {
        repo = yen.types.str;
        addr = yen.types.str;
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
                user = settings.user;
              }
              // (if settings.authorizedKeys != [ ] then { authorizedKeys = settings.authorizedKeys; } else { });
            }) peers.client.all
          );
        };
    };
    client = {
      settings = {
        paths = yen.types.opt (yen.types.listOf yen.types.str) [ ];
        startAt = yen.types.maybe yen.types.str;
        compression = yen.types.maybe yen.types.str;
        encryption = yen.types.maybe yen.types.attrs;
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
