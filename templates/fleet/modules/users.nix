# People and checked team pools (zero string tags).
{
  inputs,
  yen,
  ...
}:
{
  imports = [ inputs.yen-std.modules.nixos ];

  yen.kinds.team = { };
  yen.team = {
    dev = { };
    design = { };
  };

  yen.kinds.user.fields = {
    team = yen.types.opt yen.kinds.team yen.team.dev;
    tester = yen.types.opt yen.types.bool false;
  };

  yen.user = {
    alice = {
      team = yen.team.dev;
      tester = true;
      email = "alice@example.org";
      groups = [ "wheel" ];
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
}
