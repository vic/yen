{ yen, ... }:
let
  b = builtins;
in
{
  yen.host.nas.addr = "192.0.2.10";
  yen.host.box.addr = "192.0.2.11";

  # One `homelab` assembly expands into sshd, borg, wireguard, and monitoring via `parts`
  yen.assemblies.home = yen.kits.homelab {
    hub.at = yen.host.nas;
    node.at = yen.host.box;
  };

  yen.assemblies.pg = yen.kits.postgres {
    server.at = yen.host.nas;
    client.at = yen.host.box;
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
