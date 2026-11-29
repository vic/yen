{
  yen,
  at,
  ...
}:
{
  # Publish host metadata once for both embedded users and standalone homes.
  yen.aspects.host-facts = {
    at = yen.kinds.host;
    osConfig =
      { host, ... }:
      {
        hostName = host.name;
        inherit (host) workstation;
      };
    on.home.osConfig =
      { host, ... }:
      {
        hostName = host.name;
        inherit (host) workstation;
      };
  };

  # One desktop feature configures GDM on NixOS and dconf in embedded Home Manager.
  yen.aspects.gnome = {
    at = yen.kinds.host.where { workstation = true; };
    nixos.services.xserver.displayManager.gdm.enable = true;
    on.user.hm.dconf.enable = true;
  };

  # Shared user feature runs in BOTH embedded HM and standalone `home-manager switch`.
  yen.aspects.editor = {
    at = at.anyOf [
      yen.kinds.user
      yen.kinds.home
    ];
    hm =
      { osConfig, ... }:
      {
        programs.neovim.enable = true;
        home.sessionVariables.EDITOR_HOST = osConfig.hostName;
      };
  };
}
