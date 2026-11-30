# Kit `monitoring`: generic Prometheus server scraping node-exporter agents (opt-in firewall).
{ yen, ... }:
{
  yen.kits.monitoring.roles = {
    server = {
      min = 1;
      max = 1;
      settings = {
        port = yen.types.opt yen.types.port 9090;
        stateDir = yen.types.maybe yen.types.str;
        openFirewall = yen.types.opt yen.types.bool false;
        persist = yen.types.opt yen.types.bool true;
      };
      persist =
        { settings, ... }:
        if settings.persist then
          {
            directories = [
              (if settings.stateDir != null then "/var/lib/${settings.stateDir}" else "/var/lib/prometheus2")
            ];
          }
        else
          { };
      firewall =
        { settings, ... }:
        if settings.openFirewall then { tcp = [ settings.port ]; } else { };
      nixos =
        {
          settings,
          assembly,
          peers,
          lib,
          ...
        }:
        {
          services.prometheus = {
            enable = lib.mkDefault true;
            port = lib.mkDefault settings.port;
            scrapeConfigs = [
              {
                job_name = assembly.name;
                static_configs = [
                  {
                    targets = map (a: a.exports.target) peers.agent.all;
                  }
                ];
              }
            ];
          }
          // (if settings.stateDir != null then { inherit (settings) stateDir; } else { });
        };
    };
    agent = {
      min = 1;
      settings = {
        port = yen.types.opt yen.types.port 9100;
        openFirewall = yen.types.opt yen.types.bool false;
      };
      exports.target = yen.types.str;
      errors =
        { machine, ... }:
        if machine.addr == null then
          "monitoring agent `${machine.name}` requires `addr` for Prometheus scraping"
        else
          [ ];
      emit =
        { machine, settings, ... }:
        {
          exports.target = "${
            if machine.addr != null then machine.addr else machine.name
          }:${toString settings.port}";
        };
      firewall =
        { settings, ... }:
        if settings.openFirewall then { tcp = [ settings.port ]; } else { };
      nixos =
        { settings, lib, ... }:
        {
          services.prometheus.exporters.node = {
            enable = lib.mkDefault true;
            port = lib.mkDefault settings.port;
          };
        };
    };
  };
}
