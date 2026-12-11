# Standard multi-platform machine topology:
# - Ref-typed `system`, `channel`, and `homeMode` kinds (zero string tags!)
# - Kind inheritance via `extends` (`host`/`guest` <: `linux` <: `machine` <: `place`; `mac`/`droid` <: `machine`; `home` <: `place`)
# - `home.intercept` uses `yen.cycle.block` on OS sinks to isolate standalone `u@h` homes while spawning `user` cleanly and preserving `osConfig`
# - Platform-guarded `hmLinux` / `hmDarwin` and unified `os`, `nixos`, `darwin`, `wsl`, `droid`, `hm`, `hjem`, `maid` sinks
{
  yen,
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
  isLinuxPlace = yen.kinds.place.where { system.linux = true; };
  isDarwinPlace = yen.kinds.place.where { system.darwin = true; };
in
{
  # ── Ref-typed system, channel, and home-mode kinds (zero string tags!) ──
  yen.kinds.system.fields = {
    linux = yen.types.opt yen.types.bool false;
    darwin = yen.types.opt yen.types.bool false;
  };
  yen.system.x86_64-linux.linux = true;
  yen.system.aarch64-linux.linux = true;
  yen.system.x86_64-darwin.darwin = true;
  yen.system.aarch64-darwin.darwin = true;

  yen.kinds.channel.fields = {
    nixpkgs = yen.types.maybe yen.types.any;
    homeManager = yen.types.maybe yen.types.any;
    darwin = yen.types.maybe yen.types.any;
  };

  yen.kinds.homeMode = { };
  yen.homeMode.embedded = { };
  yen.homeMode.standalone = { };

  # ── Passive global user registry ──
  yen.kinds.user = {
    fields = {
      email = yen.types.maybe yen.types.str;
      groups = yen.types.opt (yen.types.listOf yen.types.str) [ ];
      hosts = yen.types.opt yen.types.selector yen.at.none;
      hostless = yen.types.opt yen.types.bool false;
      homeMode = yen.types.opt yen.kinds.homeMode yen.homeMode.embedded;
    };
    sinks = {
      hm = {
        reduce = yen.reduce.modules;
        allowOrphan = true;
      };
      hmLinux = {
        at = yen.at.nearest yen.kinds.place isLinuxPlace;
        reduce = yen.reduce.modules;
        allowOrphan = true;
        into.hm = { hmLinux, ... }: yen.many hmLinux;
      };
      hmDarwin = {
        at = yen.at.nearest yen.kinds.place isDarwinPlace;
        reduce = yen.reduce.modules;
        allowOrphan = true;
        into.hm = { hmDarwin, ... }: yen.many hmDarwin;
      };
      hjem = {
        reduce = yen.reduce.modules;
        allowOrphan = true;
      };
      maid = {
        reduce = yen.reduce.modules;
        allowOrphan = true;
      };
    };
  };

  # ── Places & Machines via `extends` inheritance ──
  yen.kinds.place = {
    fields = {
      system = yen.types.opt yen.kinds.system yen.system.x86_64-linux;
      channel = yen.types.maybe yen.kinds.channel;
      trusted = yen.types.opt yen.types.bool false;
      sharedPkgs = yen.types.opt yen.types.bool false;
      addr = yen.types.maybe yen.types.str;
    };
    sinks = {
      hm = {
        reduce = yen.reduce.modules;
        allowOrphan = true;
      };
      hmLinux = {
        at = isLinuxPlace;
        reduce = yen.reduce.modules;
        allowOrphan = true;
        into.hm = { hmLinux, ... }: yen.many hmLinux;
      };
      hmDarwin = {
        at = isDarwinPlace;
        reduce = yen.reduce.modules;
        allowOrphan = true;
        into.hm = { hmDarwin, ... }: yen.many hmDarwin;
      };
      osConfig = {
        reduce = yen.reduce.maybe;
        allowOrphan = true;
      };
    };
  };

  yen.kinds.machine = {
    extends = yen.kinds.place;
    fields = {
      owner = yen.types.maybe yen.kinds.user;
      users = yen.types.opt (yen.types.listOf yen.kinds.user) [ ];
      workstation = yen.types.opt yen.types.bool false;
    };
    sinks = {
      os = {
        reduce = yen.reduce.modules;
        allowOrphan = true;
        into = {
          nixos = { os, ... }: yen.many os;
          darwin = { os, ... }: yen.many os;
        };
      };
      nixos = {
        at = isLinuxPlace;
        reduce = yen.reduce.modules;
        allowOrphan = true;
      };
      darwin = {
        at = isDarwinPlace;
        reduce = yen.reduce.modules;
        allowOrphan = true;
      };
      wsl = {
        reduce = yen.reduce.modules;
        allowOrphan = true;
      };
      droid = {
        reduce = yen.reduce.modules;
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
      guest = yen.pointing yen.kinds.guest.fields.on yen.guest;
      home = yen.pointing yen.kinds.home.fields.on yen.home;
    };
  };

  yen.kinds.mac = {
    extends = yen.kinds.machine;
    fields.system = yen.types.opt yen.kinds.system yen.system.aarch64-darwin;
    spawns = {
      user = usersForMachine;
      home = yen.pointing yen.kinds.home.fields.on yen.home;
    };
  };

  yen.kinds.android = {
    extends = yen.kinds.machine;
    fields.system = yen.types.opt yen.kinds.system yen.system.aarch64-linux;
    spawns.user = usersForMachine;
  };

  yen.kinds.guest = {
    extends = yen.kinds.linux;
    fields.on = yen.kinds.host;
    spawns.user = usersForMachine;
  };

  # Standalone home (`yen.cycle.block` blocks OS sinks from leaking up to parent machine while allowing `out`, `unfree`, etc.)
  yen.kinds.home = {
    extends = yen.kinds.place;
    intercept = [
      (yen.cycle.block [
        yen.kinds.machine.sinks.os
        yen.kinds.machine.sinks.nixos
        yen.kinds.machine.sinks.darwin
        yen.kinds.machine.sinks.wsl
        yen.kinds.machine.sinks.droid
      ])
    ];
    fields = {
      user = yen.kinds.user;
      on = yen.types.maybe yen.kinds.machine;
      graphical = yen.types.opt yen.types.bool false;
    };
  };

  yen.kinds.root.spawns = {
    host = _: yen.host;
    mac = _: yen.mac;
    android = _: yen.android;
    home = yen.kinds.home.where { on = yen.at.isNull; };
  };

  yen.helpers.pkgsFor =
    place:
    if (place.channel or null) != null && (place.channel.nixpkgs or null) != null then
      place.channel.nixpkgs.legacyPackages.${place.system.name} or null
    else
      null;
}
