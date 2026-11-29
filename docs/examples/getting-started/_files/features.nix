{
  yen,
  at,
  ...
}:
{
  # 1. Pure-Nix Datalog query: developers who are also testers (`alice`).
  yen.relations.devTester =
    { U }:
    {
      head = yen.relations.devTester U;
      pos = [
        (yen.facts.user.team U yen.team.dev)
        (yen.facts.user.tester U true)
      ];
    };

  # 2. Everyone on `office`, ONLY `devTester` on `qa-box`.
  yen.relations.hostUser = [
    (
      { U, H }:
      {
        head = yen.relations.hostUser U;
        pos = [
          (yen.facts.kind yen.kinds.user U)
          (yen.facts.parent U H)
          (yen.facts.instance H yen.host.office)
        ];
      }
    )
    (
      { U, H }:
      {
        head = yen.relations.hostUser U;
        pos = [
          (yen.relations.devTester U)
          (yen.facts.parent U H)
          (yen.facts.instance H yen.host.qa-box)
        ];
      }
    )
  ];

  # Pass `yen.relations.hostUser` straight to `at`: creates NixOS accounts and Home Manager Git.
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

  # Team pools: developers get Neovim, designers get Inkscape.
  yen.aspects.dev-tools = {
    at = at.all [
      yen.relations.hostUser
      (yen.kinds.user.where { team = yen.team.dev; })
    ];
    hm.programs.neovim.enable = true;
  };

  yen.aspects.design-tools = {
    at = at.all [
      yen.relations.hostUser
      (yen.kinds.user.where { team = yen.team.design; })
    ];
    hm.home.packages = [ "inkscape" ];
  };

  # Pass `yen.relations.devTester` directly to `at` for QA tooling across NixOS and Home Manager.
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
