# Kit `postgres`: generic PostgreSQL server/client wiring (opt-in firewall, zero /etc/profile pollution).
{ yen, ... }:
let
  machineSinks = (yen.kinds.machine or { }).sinks or { };
  sinkSlot =
    name:
    if machineSinks ? ${name} then
      yen.types.opt yen.types.sink machineSinks.${name}
    else
      yen.types.sink;
in
{
  yen.kits.postgres = {
    slots = {
      nixos = sinkSlot "nixos";
      firewall = sinkSlot "firewall";
      persist = sinkSlot "persist";
    };
    roles = {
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
          {
            machine,
            settings,
            slots,
            ...
          }:
          {
            exports = {
              host = if machine.addr != null then machine.addr else machine.name;
              inherit (settings) port databases;
            };
            emit = [
              (yen.emit slots.persist (
                if settings.persist then
                  {
                    directories = [ (if settings.dataDir != null then settings.dataDir else "/var/lib/postgresql") ];
                  }
                else
                  { }
              ))
              (yen.emit slots.firewall (if settings.openFirewall then { tcp = [ settings.port ]; } else { }))
              (yen.emit slots.nixos (
                { lib, ... }:
                {
                  services.postgresql = {
                    enable = lib.mkDefault true;
                    settings.port = lib.mkDefault settings.port;
                  }
                  // (if settings.databases != [ ] then { ensureDatabases = settings.databases; } else { })
                  // (if settings.dataDir != null then { inherit (settings) dataDir; } else { });
                }
              ))
            ];
          };
      };
      client = {
        settings.envVar = yen.types.maybe yen.types.str;
        emit =
          {
            settings,
            peers,
            slots,
            ...
          }:
          if settings.envVar != null then
            [
              (yen.emit slots.nixos {
                environment.variables.${settings.envVar} =
                  "postgres://${peers.server.one.exports.host}:${toString peers.server.one.exports.port}";
              })
            ]
          else
            [ ];
      };
    };
  };
}
