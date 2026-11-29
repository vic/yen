# Two machines: `office` includes everyone; `qa-box` filters accounts in `access.nix`.
{ yen, ... }:
let
  allUsers = [
    yen.user.alice
    yen.user.bob
    yen.user.carol
  ];
in
{
  yen.host.office.users = allUsers;
  yen.host.qa-box.users = allUsers;
}
