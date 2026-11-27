# Guide: Ranked aspect settings (`settings` + `set`) and `yen.cascade`.
{
  yen,
  yenPkg,
  ...
}:
let
  res = yenPkg.eval (
    {
      yen,
      types,
      reduce,
      ...
    }:
    {
      yen.kinds.host = {
        fields.editor = types.maybe types.str;
        spawns.user = _: yen.user;
        sinks.hostCfg = {
          reduce = reduce.merge;
          into.out =
            { host, hostCfg, ... }:
            {
              hosts.${host.name} = hostCfg;
            };
        };
      };
      yen.kinds.user = {
        fields.editor = types.maybe types.str;
        sinks.cfg = {
          reduce = reduce.merge;
          intoParent.hostCfg =
            { user, cfg, ... }:
            {
              ${user.name} = cfg;
            };
        };
      };
      yen.kinds.root.spawns.host = _: yen.host;

      yen.host.box.editor = "helix";
      yen.user.alice = { };
      yen.user.bob.editor = "neovim";

      yen.aspects.ssh = {
        at = yen.kinds.host;
        settings.port = types.opt types.port 22;
        hostCfg =
          { settings, ... }:
          {
            sshPort = settings.port;
          };
      };

      # Instance-level `set` overrides aspect defaults cleanly via `reduce.layers` ranking!
      yen.host.box.set = [ (yen.aspects.ssh { port = 2222; }) ];

      # `yen.cascade` reads the nearest non-null field value along a priority list of scopes!
      yen.aspects.pick-editor = {
        at = yen.kinds.user;
        cfg =
          { user, host, ... }:
          {
            editor = yen.lib.cascade yen.kinds.user.fields.editor [
              user
              host
            ];
          };
      };
    }
  );
in
{
  yen.page.settings-and-cascade = {
    title = "Typed Aspect Settings & Cascade";
    section = yen.section.guide;
    target = "docs/settings-and-cascade.md";
    order = 70;
    summary = "Parameterize aspects with ranked `settings` (`set`) and resolve inherited field defaults with `yen.cascade`.";
    checks = {
      eval-ok = res.ok;
      ssh-port-overridden = res.out.hosts.box.sshPort == 2222;
      alice-cascaded-from-host = res.out.hosts.box.alice.editor == "helix";
      bob-kept-own-editor = res.out.hosts.box.bob.editor == "neovim";
    };
    body = ''
      ## Ranked aspect settings (`settings` + `set`)

      Declare typed `settings` on any aspect and override them per scope via `set = [ (yen.aspects.ssh { port = 2222; }) ];`.
      Settings merge deterministically by specificity rank (aspect default < selector aspect < instance `set`), and equal-rank conflicts fail cleanly with `layer-conflict`.

      ## Scoped field cascade (`yen.cascade`)

      `yen.lib.cascade FieldRef [ user host ]` returns the first non-null value for that field along your chosen scope priority order.
    '';
  };
}
