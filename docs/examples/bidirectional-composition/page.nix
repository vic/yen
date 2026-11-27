# Guide: Bidirectional composition (`reads`, `intoParent`, `sources.sinks` reactive loop).
{
  yen,
  yenPkg,
  ...
}:
let
  b = builtins;
  res = yenPkg.eval (
    {
      yen,
      types,
      reduce,
      ...
    }:
    {
      yen.kinds.host = {
        fields.addr = types.str;
        spawns.user =
          host:
          b.listToAttrs (
            map (u: {
              inherit (u) name;
              value = u;
            }) host.users
          );
        fields.users = types.opt (types.listOf yen.kinds.user) [ ];
        sinks = {
          services = {
            reduce = reduce.set;
            into.out =
              { host, services, ... }:
              {
                services.${host.name} = services;
              };
          };
          userConfigs = {
            reduce = reduce.merge;
            into.out =
              { host, userConfigs, ... }:
              {
                userConfigs.${host.name} = userConfigs;
              };
          };
        };
      };

      yen.kinds.user = {
        fields.shell = types.opt types.str "zsh";
        sinks.hm = {
          reduce = reduce.merge;
          intoParent.userConfigs =
            { user, hm, ... }:
            {
              ${user.name} = hm;
            };
        };
      };

      yen.kinds.root.spawns.host = _: yen.host;

      yen.user.vic = { };
      yen.host.dev = {
        addr = "10.0.0.5";
        users = [ yen.user.vic ];
      };

      # User aspect emits up to host `services` (`docker`)!
      yen.aspects.vic-needs-docker = {
        at = yen.user.vic;
        services = "docker";
      };

      # User aspect reacts to parent host's reduced `services` sink and configures shell alias!
      yen.aspects.docker-shell-alias = {
        at = yen.kinds.user;
        hm =
          { sinks, ... }:
          if b.elem "docker" sinks.services then { alias = "d=docker"; } else { };
      };
    }
  );
in
{
  yen.page.bidirectional-composition = {
    title = "Bidirectional Composition";
    section = yen.section.guide;
    target = "docs/bidirectional-composition.md";
    order = 60;
    summary = "Users emit requirements up to hosts, and hosts feed reduced sink state back down into user configs.";
    checks = {
      eval-ok = res.ok;
      host-got-docker = res.out.services.dev == [ "docker" ];
      user-reacted-to-host = res.out.userConfigs.dev.vic.alias == "d=docker";
    };
    body = ''
      Unlike one-way top-down configuration trees, Yen's Cycle.js fixpoint supports clean bidirectional composition:

      1. **Upward flow**: a child scope (`user`) emits into an ancestor sink (`host.sinks.services`) or forwards via `intoParent`.
      2. **Downward reaction**: an aspect inspects `sinks.services` (the lazily reduced value on the parent host) to reactively adapt user config — with zero manual ordering or circular evaluation.
    '';
  };
}
