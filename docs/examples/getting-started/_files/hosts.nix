{ yen, ... }:
{
  yen.user.alice.email = "alice@example.org";

  yen.host.laptop = {
    addr = "192.0.2.10";
    users = [ yen.user.alice ];
  };
  yen.host.vps.addr = "192.0.2.11";
}
