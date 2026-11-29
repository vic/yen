# Machines in the fleet: `office` includes everyone; `qa-box` filters accounts in `access.nix`.
{ yen, ... }:
let
  allUsers = [
    yen.user.alice
    yen.user.bob
    yen.user.carol
  ];
in
{
  yen.host.office = {
    system = yen.system.x86_64-linux;
    workstation = true;
    users = allUsers;
  };

  yen.host.qa-box = {
    system = yen.system.x86_64-linux;
    users = allUsers;
  };
}
