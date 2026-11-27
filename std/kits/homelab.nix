# Kit `homelab`: composes `sshd`, `borg`, `monitoring`, and `wireguard` via `parts` with zero boilerplate!
{ yen, ... }:
{
  imports = [
    ./sshd.nix
    ./borg.nix
    ./monitoring.nix
    ./wireguard.nix
  ];

  yen.kits.homelab = {
    roles = {
      hub = {
        min = 1;
        max = 1;
      };
      node = {
        min = 1;
      };
    };
    parts = { roles, ... }: {
      sshd = yen.kits.sshd {
        server.at = [
          roles.hub.at
          roles.node.at
        ];
      };
      backups = yen.kits.borg {
        server.at = roles.hub.at;
        client.at = roles.node.at;
      };
      metrics = yen.kits.monitoring {
        server.at = roles.hub.at;
        agent.at = [
          roles.hub.at
          roles.node.at
        ];
      };
      mesh = yen.kits.wireguard {
        peer.at = [
          roles.hub.at
          roles.node.at
        ];
      };
    };
  };
}
