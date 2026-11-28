# Verifies the `kits.nix` hero tab: reusable homelab + postgres kits wired across nas and worker.
{ yen, ... }:
let
  b = builtins;
in
{
  yen.host.nas.addr = "192.0.2.10";
  yen.host.worker.addr = "192.0.2.11";

  yen.assemblies.home = yen.kits.homelab {
    hub.at = yen.host.nas;
    node.at = yen.host.worker;
  };

  yen.assemblies.app-db = yen.kits.postgres {
    server = {
      at = yen.host.nas;
      settings.database = "app";
    };
    client.at = yen.host.worker;
  };

  yen.kinds.host.sinks = {
    firewall.into.out =
      { host, firewall, ... }:
      {
        ports.${host.name} = b.concatMap (r: (r.tcp or [ ]) ++ (r.udp or [ ])) firewall;
      };
    persist.into.out =
      { host, persist, ... }:
      {
        persist.${host.name} = b.concatMap (p: p.directories or [ ]) persist;
      };
  };
}
