# Std: Catalog of all 9 zero-dep kits shipped in `std/kits/`.
{
  yen,
  yenPkg,
  std,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  res = yenPkg.eval [
    std.modules.all
    std.kits.sshd
    std.kits.borg
    std.kits.postgres
    std.kits.wireguard
    std.kits.monitoring
    std.kits.homelab
    ./_files/homelab.nix
  ];
in
{
  yen.page.standard-kits = {
    title = "Built-In Kits Catalog";
    section = yen.section.std;
    target = "docs/standard-kits.md";
    order = 40;
    summary = "Compose 9 zero-dependency kits from `std`: sshd, borg, postgres, wireguard, monitoring, remote-builders, disko, facter, and homelab.";
    checks = {
      eval-ok = res.ok;
      nas-got-ssh-wg-pg =
        b.elem 22 res.out.ports.nas
        && b.elem 51820 res.out.ports.nas
        && b.elem "/var/lib/postgresql" res.out.persist.nas;
      box-got-ssh-and-wg = b.elem 22 res.out.ports.box && b.elem 51820 res.out.ports.box;
    };
    body = ''
      The `std/` sub-flake ships 9 zero-dependency kits ready to wire into any fleet using `yen.assemblies`:

      ${d.table
        [ "Kit" "Roles" "What it configures" ]
        [
          [
            "`std.kits.sshd`"
            "`server`"
            "OpenSSH daemon, hardened settings, and firewall TCP port"
          ]
          [
            "`std.kits.borg`"
            "`server`, `client`"
            "Borg backup repository on server and scheduled client jobs"
          ]
          [
            "`std.kits.postgres`"
            "`server`, `client`"
            "PostgreSQL service, `/var/lib/postgresql` persistence, and client connection exports"
          ]
          [
            "`std.kits.wireguard`"
            "`peer`"
            "Full-mesh WireGuard peer configuration and UDP port"
          ]
          [
            "`std.kits.monitoring`"
            "`server`, `agent`"
            "Prometheus server scraping every agent host automatically"
          ]
          [
            "`std.kits.remote-builders`"
            "`builder`, `client`"
            "Distributed Nix build machines wired from builder capabilities"
          ]
          [
            "`std.kits.disko`"
            "`target`"
            "Typed disk layouts (`single-ext4`, `btrfs-luks`, `zfs-mirror`) via refs"
          ]
          [
            "`std.kits.facter`"
            "`target`"
            "Per-host `nixos-facter` report wiring"
          ]
          [
            "`std.kits.homelab`"
            "`hub`, `node`"
            "Bundle kit composing `sshd`, `borg`, `wireguard`, and `monitoring` via `parts`"
          ]
        ]
      }

      Here, two assemblies wire a full homelab plus PostgreSQL across `nas` and `box`:

      ${d.file ./_files/homelab.nix "modules/homelab.nix"}

      Verify the assemblies and inspect the generated firewall ports and persistent directories:

      ${d.sh ''
        nix eval .#yen.ok
        nix eval --json .#ports
        nix eval --json .#persist
      ''}

      ${d.output "nix eval .#ports + .#persist" res.out}

      With `std.lib.firewallModule`, `std.lib.persistModule`, and `std.lib.nixos` wired, deploy `nas` via `sudo nixos-rebuild switch --flake .#nas`.

      Next, see everyday NixOS patterns in [Many Hosts & Data-Driven Roles](/recipes/nixos-hosts-and-roles/).
    '';
  };
}
