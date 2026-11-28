{
  yen,
  at,
  ...
}:
{
  # Host publishes its `osConfig` into the `osConfig` sink
  yen.aspects.host-os = {
    at = yen.kinds.host;
    osConfig = { host, ... }: { hostName = host.name; };
  };

  # One desktop feature sets BOTH system service and child user config via `on.user`
  yen.aspects.gnome = {
    at = yen.host.desk;
    sys = "gdm";
    on.user.use = [ yen.aspects.gnome-dconf ];
  };

  yen.aspects.gnome-dconf.hm.dconf = true;

  # Shared home aspect runs on BOTH embedded `user` and standalone `home`, reading parent `osConfig`
  yen.aspects.editor = {
    at = at.anyOf [
      yen.kinds.user
      yen.kinds.home
    ];
    hm =
      { osConfig, ... }:
      {
        editorHost = osConfig.hostName;
      };
  };
}
