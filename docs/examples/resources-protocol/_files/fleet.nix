{ yen, ... }:
{
  yen.user.dev = { };
  yen.host.box = {
    addr = "192.0.2.10";
    users = [ yen.user.dev ];
  };

  yen.aspects.code-editor = {
    at = yen.user.dev;
    unfree = [ "vscode" ];
  };

  yen.aspects.web-app = {
    at = yen.host.box;
    services = [
      {
        name = "app";
        port = 8080;
      }
    ];
    firewall = {
      tcp = [
        80
        443
      ];
    };
    secrets = [
      {
        name = "app-key";
        path = "/run/secrets/app-key";
      }
    ];
  };

  # Expose collected resources on `out` for inspection
  yen.kinds.host.sinks = {
    unfree.into.out = { host, unfree, ... }: { unfree.${host.name} = unfree; };
    services.into.out = { host, services, ... }: { services.${host.name} = services; };
    firewall.into.out = { host, firewall, ... }: { firewall.${host.name} = firewall; };
    secrets.into.out = { host, secrets, ... }: { secrets.${host.name} = secrets; };
  };
}
