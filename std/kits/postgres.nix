# Kit `postgres`: real PostgreSQL server + app clients with isolated connection URL exports & persist.
{ types, ... }:
{
  yen.kits.postgres.roles = {
    server = {
      min = 1;
      max = 1;
      settings = {
        database = types.opt types.str "app";
        port = types.opt types.port 5432;
      };
      exports = {
        url = types.str;
        inherit (types) port;
      };
      emit = { machine, settings, ... }: {
        exports = {
          url = "postgres://${machine.addr}:${toString settings.port}/${settings.database}";
          inherit (settings) port;
        };
      };
      persist.directories = [ "/var/lib/postgresql" ];
      firewall = { settings, ... }: {
        tcp = [ settings.port ];
      };
      nixos = { settings, ... }: {
        services.postgresql = {
          enable = true;
          ensureDatabases = [ settings.database ];
          settings.port = settings.port;
        };
      };
    };
    client = {
      settings.envVar = types.opt types.str "DATABASE_URL";
      nixos = { settings, peers, ... }: {
        environment.variables.${settings.envVar} = peers.server.one.exports.url;
      };
    };
  };
}
