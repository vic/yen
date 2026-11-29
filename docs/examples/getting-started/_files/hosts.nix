{
  yen,
  std,
  types,
  ...
}:
let
  developers = [
    yen.user.alice
    yen.user.bob
  ];
  designers = [ yen.user.carol ];
in
{
  imports = [ std.modules.all ];

  # Checked user pools (developers & designers) and a tester flag.
  yen.kinds.team = { };
  yen.team = {
    dev = { };
    design = { };
  };

  yen.kinds.user.fields = {
    team = types.opt yen.kinds.team yen.team.dev;
    tester = types.opt types.bool false;
  };

  yen.user = {
    alice = {
      team = yen.team.dev;
      tester = true;
      email = "alice@example.org";
    };
    bob = {
      team = yen.team.dev;
      email = "bob@example.org";
    };
    carol = {
      team = yen.team.design;
      tester = true;
      email = "carol@example.org";
    };
  };

  # Two hosts: `office` includes everyone; `qa-box` filters to dev testers in `features.nix`.
  yen.host.office.users = developers ++ designers;
  yen.host.qa-box.users = developers ++ designers;
}
