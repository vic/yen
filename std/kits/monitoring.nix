# Kit `monitoring`: real Prometheus server scraping node exporters across all `agent` peers.
{ types, ... }:
{
  yen.kits.monitoring.roles = {
    server = {
      min = 1;
      max = 1;
      settings.port = types.opt types.port 9090;
      persist.directories = [ "/var/lib/prometheus2" ];
      firewall = { settings, ... }: {
        tcp = [ settings.port ];
      };
      nixos =
        {
          settings,
          assembly,
          peers,
          ...
        }:
        {
          services.prometheus = {
            enable = true;
            inherit (settings) port;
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
          };
        };
    };
    agent = {
      min = 1;
      settings.port = types.opt types.port 9100;
      exports.target = types.str;
      emit = { machine, settings, ... }: {
        exports.target = "${machine.addr}:${toString settings.port}";
      };
      firewall = { settings, ... }: {
        tcp = [ settings.port ];
      };
      nixos = { settings, ... }: {
        services.prometheus.exporters.node = {
          enable = true;
          inherit (settings) port;
        };
      };
    };
  };
}
