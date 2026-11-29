{ yen, ... }:
{
  # Allowed: touches only `web`'s `firewall` sink.
  yen.aspects.web-http = {
    at = yen.host.web;
    firewall.tcp = [ 80 ];
  };
}
