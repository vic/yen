{
  yen,
  std,
  ...
}:
{
  imports = [
    std.modules.all
    std.kits.sshd
  ];

  # 1. A two-role backup kit: server exports its endpoint; clients pull it from `peers.server.one`.
  yen.kits.backup.roles = {
    server = {
      min = 1;
      max = 1;
      exports.repoHost = yen.types.str;
      emit = { host, ... }: { exports.repoHost = host.addr; };
      persist.directories = [ "/srv/backups" ];
    };
    client = {
      min = 1;
      settings.schedule = yen.types.opt yen.types.str "daily";
      nixos =
        {
          assembly,
          settings,
          peers,
          ...
        }:
        {
          services.borgbackup.jobs.${assembly.name} = {
            repo = "borg@${peers.server.one.exports.repoHost}:/srv/backups";
            startAt = settings.schedule;
          };
        };
    };
  };

  # 2. Bundle kit: compose `backup` + `sshd` using `parts` with zero boilerplate!
  yen.kits.managed-backup = {
    roles = {
      vault = {
        min = 1;
        max = 1;
      };
      node.min = 1;
    };
    parts =
      { roles, ... }:
      {
        ssh = yen.kits.sshd {
          server.at = [
            roles.vault.at
            roles.node.at
          ];
        };
        borg = yen.kits.backup {
          server.at = roles.vault.at;
          client.at = roles.node.at;
        };
      };
  };
}
