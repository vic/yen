{
  inputs,
  yen,
  ...
}:
let
  std = inputs.yen-std;
in
{
  imports = [
    std.modules.all
    std.kits.sshd
    std.kits.borg
    std.kits.wireguard
    std.kits.monitoring
    std.kits.postgres
    std.kits.homelab
  ];

  yen.host.nas = {
    addr = "10.0.0.10";
    system = yen.system.x86_64-linux;
  };

  yen.host.worker = {
    addr = "10.0.0.11";
    system = yen.system.x86_64-linux;
  };

  yen.assemblies.home-cluster = yen.kits.homelab {
    hub.at = yen.host.nas;
    node.at = yen.host.worker;
  };

  yen.assemblies.app-db = yen.kits.postgres {
    server = {
      at = yen.host.nas;
      settings.database = "homelab";
    };
    client.at = yen.host.worker;
  };

  # Pure-Nix Datalog invariant: every host must participate in the sshd kit!
  yen.invariants.every-host-has-sshd =
    { H }:
    {
      bad = H;
      pos = [ (yen.facts.kind yen.kinds.host H) ];
      neg = [ (yen.facts.has yen.kits.sshd.roles.server H) ];
    };

  yen.kinds.host.sinks.firewall.into.out =
    { host, firewall, ... }:
    {
      firewall.${host.name} = firewall;
    };

  yen.kinds.host.sinks.persist.into.out =
    { host, persist, ... }:
    {
      persist.${host.name} = persist;
    };
}
