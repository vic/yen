# Access rules live in their own semantic file as pure-Nix Datalog relations.
{ yen, ... }:
{
  # Developers who are also testers (`alice`).
  yen.relations.devTester =
    { U }:
    {
      head = yen.relations.devTester U;
      pos = [
        (yen.facts.user.team U yen.team.dev)
        (yen.facts.user.tester U true)
      ];
    };

  # Everyone has an account on `office`; only `devTester` has an account on `qa-box`.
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
}
