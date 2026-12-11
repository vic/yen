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

  # Helper aspect pulled in by `roles.server.use` below.
  yen.aspects.backup-metrics.nixos.services.prometheus.exporters.node.enable = true;

  # 1. A self-contained two-role backup kit:
  #    - Typed `slots` allow binding custom sinks via `.bind { ... }` (defaulting to standard host sinks)
  #    - `roles.server` uses `use` and an inline `invariant` with `yen.facts.has` (zero `_member`!)
  #    - `provides.fields` populates host fields in Stage 2 pure DAG order (`graphs.topo`)
  yen.kinds.host.fields.backupRepos = yen.types.combine yen.reduce.flat (
    yen.types.opt (yen.types.listOf yen.types.str) [ ]
  );

  yen.kits.backup = {
    slots = {
      nixos = yen.types.opt yen.types.sink yen.kinds.machine.sinks.nixos;
      persist = yen.types.opt yen.types.sink yen.kinds.machine.sinks.persist;
    };
    # Kit-level invariant checking role membership directly on `H` via `yen.facts.has` (no `_member`).
    invariants.server-has-addr =
      { H }:
      {
        bad = H;
        message = "backup server host must declare `addr`";
        pos = [
          (yen.facts.has yen.kits.backup.roles.server H)
          (yen.facts.host.addr H null)
        ];
      };
    roles = {
      server = {
        min = 1;
        max = 1;
        use = [ yen.aspects.backup-metrics ];
        exports.repoHost = yen.types.str;
        emit =
          { host, slots, ... }:
          {
            exports.repoHost = host.addr;
            emit = [
              (yen.emit slots.persist { directories = [ "/srv/backups" ]; })
            ];
          };
      };
      client = {
        min = 1;
        settings.schedule = yen.types.opt yen.types.str "daily";
        provides.fields.backupRepos = {
          reads = [ yen.kinds.host.fields.addr ];
          value = { name, inst, ... }: [ "borg@${name}@${inst.addr}" ];
        };
        invariant =
          { H }:
          {
            bad = H;
            message = "backup client must have an address";
            pos = [
              (yen.facts.has yen.kits.backup.roles.client H)
              (yen.facts.host.addr H null)
            ];
          };
        emit =
          {
            assembly,
            settings,
            peers,
            slots,
            ...
          }:
          [
            (yen.emit slots.nixos {
              services.borgbackup.jobs.${assembly.name} = {
                repo = "borg@${peers.server.one.exports.repoHost}:/srv/backups";
                startAt = settings.schedule;
              };
            })
          ];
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

  # 3. Single-role shorthand kit with kit-scoped `aspects`, `private` sinks, and typed `slots`:
  #    no `roles = { ... }` wrapper needed when a kit has one role (`default`).
  yen.kits.motd = {
    slots.nixos = yen.types.opt yen.types.sink yen.kinds.machine.sinks.nixos;
    settings.banner = yen.types.opt yen.types.str "Managed by Yen";
    private.sinks.host.notes = {
      reduce = yen.reduce.list;
      allowOrphan = true;
    };
    aspects.banner-note.emit = [
      (yen.emit yen.kits.motd.private.sinks.notes "kit-private-ok")
    ];
    use = [ yen.kits.motd.aspects.banner-note ];
    emit =
      { settings, slots, ... }:
      [
        (yen.emit slots.nixos { users.motd = settings.banner; })
      ];
  };
}
