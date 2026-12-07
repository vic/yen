# Kit `deploy-user`: dedicated non-wheel deploy SSH user with scoped passwordless sudo for deploy-rs activation.
{ yen, ... }:
{
  yen.kits.deploy-user.roles.target = {
    min = 1;
    settings = {
      user = yen.types.opt yen.types.str "deploy";
      authorizedKeys = yen.types.opt (yen.types.listOf yen.types.str) [ ];
      extraGroups = yen.types.opt (yen.types.listOf yen.types.str) [ "systemd-journal" ];
      trustedUser = yen.types.opt yen.types.bool false;
      sudoCommands = yen.types.opt (yen.types.listOf yen.types.str) [
        "/nix/store/*/activate-rs *"
        "/run/current-system/sw/bin/rm /tmp/deploy-rs-canary-*"
      ];
    };
    exports.user = yen.types.str;
    emit =
      { settings, ... }:
      {
        exports.user = settings.user;
      };
    nixos =
      { settings, lib, ... }:
      {
        users.users.${settings.user} = {
          isNormalUser = lib.mkDefault true;
          inherit (settings) extraGroups;
        }
        // (
          if settings.authorizedKeys != [ ] then
            { openssh.authorizedKeys.keys = settings.authorizedKeys; }
          else
            { }
        );
      }
      // (
        if settings.sudoCommands != [ ] then
          {
            security.sudo.extraRules = [
              {
                users = [ settings.user ];
                commands = map (cmd: {
                  command = cmd;
                  options = [ "NOPASSWD" ];
                }) settings.sudoCommands;
              }
            ];
          }
        else
          { }
      )
      // (
        if settings.trustedUser then
          {
            nix.settings.trusted-users = [ settings.user ];
          }
        else
          { }
      );
  };
}
