{ yen, ... }:
{
  yen.host.api = {
    env = yen.env.prod;
    addr = "198.51.100.10";
  };

  yen.host.sandbox = {
    env = yen.env.dev;
    addr = "198.51.100.20";
    debug = true;
  };
}
