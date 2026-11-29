# OS and Home Manager features targeted via plain selectors and `access.nix` relations.
{
  yen,
  at,
  ...
}:
{
  yen.aspects.base-os = {
    at = yen.kinds.host;
    nixos =
      { host, ... }:
      {
        networking.hostName = host.name;
        system.stateVersion = "25.05";
      };
  };

  yen.aspects.accounts = {
    at = yen.relations.hostUser;
    nixos =
      { user, ... }:
      {
        users.users.${user.name} = {
          isNormalUser = true;
          extraGroups = user.groups;
        };
      };
    hm =
      { user, ... }:
      {
        home.username = user.name;
        home.homeDirectory = "/home/${user.name}";
        home.stateVersion = "25.05";
        programs.git = {
          enable = true;
          userEmail = user.email;
        };
      };
  };

  yen.aspects.dev-tools = {
    at = at.all [
      yen.relations.hostUser
      (yen.kinds.user.where { team = yen.team.dev; })
    ];
    hm.programs.neovim.enable = true;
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
