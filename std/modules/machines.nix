# Standard multi-platform machine topology:
# - Ref-typed `system`, `channel`, and `homeMode` kinds (zero string tags!)
# - Kind inheritance via `extends` (`host`/`guest` <: `linux` <: `machine` <: `place`; `mac`/`droid` <: `machine`; `home` <: `place`)
# - `home.wall = true` isolates standalone `u@h` homes while spawning `user` cleanly and preserving `osConfig`
# - Platform-guarded `hmLinux` / `hmDarwin` and unified `os`, `nixos`, `darwin`, `wsl`, `droid`, `hm`, `hjem`, `maid` sinks
{
  yen,
  at,
  types,
  reduce,
  ...
}:
let
  b = builtins;
  usersForMachine =
    machine:
    b.listToAttrs (
      map (u: {
        inherit (u) name;
        value = u;
      }) machine.users
    );
  hostlessHomes =
    _:
    b.listToAttrs (
      b.concatMap (
        n:
        if yen.home.${n}.on == null then
          [
            {
              name = n;
              value = yen.home.${n};
            }
          ]
        else
          [ ]
      ) (b.attrNames yen.home)
    );
  isLinuxPlace = yen.kinds.place.where { system.linux = true; };
  isDarwinPlace = yen.kinds.place.where { system.darwin = true; };
in
{
  # ── Ref-typed system, channel, and home-mode kinds (zero string tags!) ──
  yen.kinds.system.fields = {
    linux = types.opt types.bool false;
    darwin = types.opt types.bool false;
  };
  yen.system.x86_64-linux.linux = true;
  yen.system.aarch64-linux.linux = true;
  yen.system.x86_64-darwin.darwin = true;
  yen.system.aarch64-darwin.darwin = true;

  yen.kinds.channel.fields = {
    nixpkgs = types.maybe types.any;
    homeManager = types.maybe types.any;
    darwin = types.maybe types.any;
  };

  yen.kinds.homeMode = { };
  yen.homeMode.embedded = { };
  yen.homeMode.standalone = { };

  # ── Passive global user registry ──
  yen.kinds.user = {
    fields = {
      email = types.maybe types.str;
      groups = types.opt (types.listOf types.str) [ ];
      hosts = types.opt types.selector at.none;
      hostless = types.opt types.bool false;
      homeMode = types.opt yen.kinds.homeMode yen.homeMode.embedded;
    };
    sinks = {
      hm = {
        reduce = reduce.modules;
        allowOrphan = true;
      };
      hmLinux = {
        at = at.nearest yen.kinds.place isLinuxPlace;
        reduce = reduce.modules;
        allowOrphan = true;
        into.hm = { hmLinux, ... }: yen.lib.many hmLinux;
      };
      hmDarwin = {
        at = at.nearest yen.kinds.place isDarwinPlace;
        reduce = reduce.modules;
        allowOrphan = true;
        into.hm = { hmDarwin, ... }: yen.lib.many hmDarwin;
      };
      hjem = {
        reduce = reduce.modules;
        allowOrphan = true;
      };
      maid = {
        reduce = reduce.modules;
        allowOrphan = true;
      };
    };
  };

  # ── Places & Machines via `extends` inheritance ──
  yen.kinds.place = {
    fields = {
      system = types.opt yen.kinds.system yen.system.x86_64-linux;
      channel = types.maybe yen.kinds.channel;
      trusted = types.opt types.bool false;
      sharedPkgs = types.opt types.bool false;
      addr = types.maybe types.str;
    };
    sinks = {
      hm = {
        reduce = reduce.modules;
        allowOrphan = true;
      };
      hmLinux = {
        at = isLinuxPlace;
        reduce = reduce.modules;
        allowOrphan = true;
        into.hm = { hmLinux, ... }: yen.lib.many hmLinux;
      };
      hmDarwin = {
        at = isDarwinPlace;
        reduce = reduce.modules;
        allowOrphan = true;
        into.hm = { hmDarwin, ... }: yen.lib.many hmDarwin;
      };
      osConfig = {
        reduce = reduce.maybe;
        allowOrphan = true;
      };
    };
  };

  yen.kinds.machine = {
    extends = yen.kinds.place;
    fields = {
      owner = types.maybe yen.kinds.user;
      users = types.opt (types.listOf yen.kinds.user) [ ];
      workstation = types.opt types.bool false;
    };
    sinks = {
      os = {
        reduce = reduce.modules;
        allowOrphan = true;
        into = {
          nixos = { os, ... }: yen.lib.many os;
          darwin = { os, ... }: yen.lib.many os;
        };
      };
      nixos = {
        at = isLinuxPlace;
        reduce = reduce.modules;
        allowOrphan = true;
      };
      darwin = {
        at = isDarwinPlace;
        reduce = reduce.modules;
        allowOrphan = true;
      };
      wsl = {
        reduce = reduce.modules;
        allowOrphan = true;
      };
      droid = {
        reduce = reduce.modules;
        allowOrphan = true;
      };
    };
  };

  yen.kinds.linux = {
    extends = yen.kinds.machine;
  };

  yen.kinds.host = {
    extends = yen.kinds.linux;
    spawns = {
      user = usersForMachine;
      guest = yen.lib.pointing yen.kinds.guest.fields.on yen.guest;
      home = yen.lib.pointing yen.kinds.home.fields.on yen.home;
    };
  };

  yen.kinds.mac = {
    extends = yen.kinds.machine;
    fields.system = types.opt yen.kinds.system yen.system.aarch64-darwin;
    spawns = {
      user = usersForMachine;
      home = yen.lib.pointing yen.kinds.home.fields.on yen.home;
    };
  };

  yen.kinds.android = {
    extends = yen.kinds.machine;
    fields.system = types.opt yen.kinds.system yen.system.aarch64-linux;
    spawns.user = usersForMachine;
  };

  yen.kinds.guest = {
    extends = yen.kinds.linux;
    fields.on = yen.kinds.host;
    spawns.user = usersForMachine;
  };

  # Standalone home (`wall = true` blocks OS sinks from leaking up to parent machine while allowing `out`)
  yen.kinds.home = {
    extends = yen.kinds.place;
    wall = true;
    passUp = [ yen.kinds.root.sinks.out ];
    fields = {
      user = yen.kinds.user;
      on = types.maybe yen.kinds.machine;
      graphical = types.opt types.bool false;
    };
  };

  yen.kinds.root.spawns = {
    host = _: yen.host;
    mac = _: yen.mac;
    android = _: yen.android;
    home = hostlessHomes;
  };
}
