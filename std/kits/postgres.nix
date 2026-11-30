# Kit `postgres`: generic PostgreSQL server/client wiring (opt-in firewall, zero /etc/profile pollution).
{ yen, ... }:
{
  yen.kits.postgres.roles = {
    server = {
      min = 1;
      max = 1;
      settings = {
        port = yen.types.opt yen.types.port 5432;
        databases = yen.types.opt (yen.types.listOf yen.types.str) [ ];
        dataDir = yen.types.maybe yen.types.str;
        openFirewall = yen.types.opt yen.types.bool false;
        persist = yen.types.opt yen.types.bool true;
      };
      exports = {
        host = yen.types.str;
        inherit (yen.types) port;
        databases = yen.types.listOf yen.types.str;
      };
      errors =
        { machine, ... }:
        if machine.addr == null then
          "postgres server `${machine.name}` requires `addr` to export connection info"
        else
          [ ];
      emit =
        { machine, settings, ... }:
        {
          exports = {
            host = if machine.addr != null then machine.addr else machine.name;
            inherit (settings) port databases;
          };
        };
      persist =
        { settings, ... }:
        if settings.persist then
          {
            directories = [ (if settings.dataDir != null then settings.dataDir else "/var/lib/postgresql") ];
          }
        else
          { };
      firewall =
        { settings, ... }:
        if settings.openFirewall then { tcp = [ settings.port ]; } else { };
      nixos =
        { settings, lib, ... }:
        {
          services.postgresql = {
            enable = lib.mkDefault true;
            settings.port = lib.mkDefault settings.port;
          }
          // (if settings.databases != [ ] then { ensureDatabases = settings.databases; } else { })
          // (if settings.dataDir != null then { inherit (settings) dataDir; } else { });
        };
    };
    client = {
      settings.envVar = yen.types.maybe yen.types.str;
      nixos =
        { settings, peers, ... }:
        if settings.envVar != null then
          {
            environment.variables.${settings.envVar} =
              "postgres://${peers.server.one.exports.host}:${toString peers.server.one.exports.port}";
          }
        else
          { };
    };
  };
}
