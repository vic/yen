{ yen, ... }:
let
  b = builtins;
  allHosts = {
    instances = yen.kinds.host;
  };
in
{
  # Guest services forward upward into `host.sinks.containers`
  yen.aspects.guest-web = {
    at = yen.guest.web;
    services = "nginx";
  };

  yen.aspects.guest-db = {
    at = yen.guest.db;
    services = "postgres";
  };

  # Cross-host peer list via Tree Driver: zero `nixosConfigurations` recursion
  yen.aspects.known-hosts = {
    at = yen.kinds.host;
    cycle =
      { host, tree, ... }:
      {
        tree = [ allHosts ];
        knownHosts = b.listToAttrs (
          map (other: {
            inherit (other) name;
            value = other.addr;
          }) (b.filter (other: !yen.lib.same other host) (tree.select allHosts))
        );
      };
  };
}
