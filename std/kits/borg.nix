# Kit `borg`: real BorgBackup server + clients with isolated assembly exports, persist paths,
# and automatic `sshd` sub-kit composition via `parts`.
{ yen, types, ... }:
{
  imports = [ ./sshd.nix ];

  yen.kits.borg = {
    roles = {
      server = {
        min = 1;
        max = 1;
        settings = {
          user = types.opt types.str "borg";
          baseDir = types.opt types.str "/srv/borg";
        };
        exports = {
          repo = types.str;
          addr = types.str;
        };
        emit = { machine, settings, ... }: {
          exports = {
            repo = "${settings.user}@${machine.addr}:${settings.baseDir}";
            inherit (machine) addr;
          };
        };
        persist = { settings, ... }: {
          directories = [ settings.baseDir ];
        };
        nixos = { settings, peers, ... }: {
          services.borgbackup.repos = builtins.listToAttrs (
            map (c: {
              name = c.scope.name;
              value = {
                path = "${settings.baseDir}/${c.scope.name}";
                inherit (settings) user;
              };
            }) peers.client.all
          );
        };
      };
      client = {
        settings = {
          startAt = types.opt types.str "daily";
          paths = types.opt (types.listOf types.str) [ "/var/lib" ];
          compression = types.opt types.str "auto,zstd";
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
              inherit (settings) startAt paths compression;
              encryption.mode = "repokey-blake2";
            };
          };
      };
    };
    parts = { roles, ... }: {
      sshd = yen.kits.sshd {
        server.at = roles.server.at;
      };
    };
  };
}
