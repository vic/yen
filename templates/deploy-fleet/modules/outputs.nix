# Wire sinks into NixOS configurations, external modules, and inspection outputs.
{
  inputs,
  yen,
  ...
}:
let
  std = inputs.yen-std;
in
{
  yen.kinds.host.sinks.firewall.into.nixos = std.lib.firewallModule {
    from = yen.kinds.machine.sinks.firewall;
  };

  yen.aspects.external-modules = {
    at = yen.kinds.host;
    nixos = _: {
      imports = [
        inputs.disko.nixosModules.disko
        inputs.agenix.nixosModules.default
      ];
    };
  };

  yen.kinds.host.sinks.nixos.into.out = std.lib.nixos {
    from = yen.kinds.host.sinks.nixos;
    builder = inputs.nixpkgs.lib.nixosSystem;
  };

  yen.kinds.host.sinks = {
    ports.into.out =
      { host, ports, ... }:
      {
        ports.${host.name} = ports;
      };
    firewall.into.out =
      { host, firewall, ... }:
      {
        firewall.${host.name} = firewall;
      };
    services.into.out =
      { host, services, ... }:
      {
        services.${host.name} = services;
      };
  };
}
