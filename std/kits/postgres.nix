# Kit `postgres`: generic PostgreSQL server/client wiring (opt-in firewall, zero /etc/profile pollution).
{ types, ... }:
{
  yen.kits.postgres.roles = {
    server = {
      min = 1;
      max = 1;
      settings = {
        port = types.opt types.port 5432;
        databases = types.opt (types.listOf types.str) [ ];
        dataDir = types.maybe types.str;
        openFirewall = types.opt types.bool false;
        persist = types.opt types.bool true;
      };
      exports = {
        host = types.str;
        inherit (types) port;
        databases = types.listOf types.str;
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
      settings.envVar = types.maybe types.str;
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
