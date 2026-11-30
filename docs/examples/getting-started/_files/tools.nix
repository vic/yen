# NixOS and Home Manager features using `access.nix` relations directly on `at`.
{
  yen,
  ...
}:
{
  yen.aspects.accounts = {
    at = yen.relations.hostUser;
    nixos =
      { user, ... }:
      {
        users.users.${user.name}.isNormalUser = true;
      };
    hm =
      { user, ... }:
      {
        programs.git = {
          enable = true;
          userEmail = user.email;
        };
      };
  };

  yen.aspects.dev-tools = {
    at = yen.at.all [
      yen.relations.hostUser
      (yen.kinds.user.where { team = yen.team.dev; })
    ];
    hm.programs.neovim.enable = true;
  };

  yen.aspects.design-tools = {
    at = yen.at.all [
      yen.relations.hostUser
      (yen.kinds.user.where { team = yen.team.design; })
    ];
    hm.home.packages = [ "inkscape" ];
  };

  yen.aspects.qa-tools = {
    at = yen.relations.devTester;
    nixos =
      { user, ... }:
      {
        users.users.${user.name}.extraGroups = [ "docker" ];
      };
    hm.programs.zsh.shellAliases.qa = "pytest";
  };
}
