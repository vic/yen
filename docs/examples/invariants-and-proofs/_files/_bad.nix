{ yen, ... }:
{
  # Mistake: debug enabled on a production host AND duplicate IP address.
  yen.host.api = {
    env = yen.env.prod;
    addr = "198.51.100.10";
    debug = true;
  };

  yen.host.worker = {
    env = yen.env.prod;
    addr = "198.51.100.10";
  };
}
