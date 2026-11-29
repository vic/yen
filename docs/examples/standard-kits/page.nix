# Std: Catalog of all 9 zero-dependency kits shipped in `std/kits/`.
{
  yen,
  yenPkg,
  std,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  res = yenPkg.eval {
    args = {
      inherit std;
    };
    modules = [
      ./_files/homelab.nix
      d.stdOut
      (
        { yen, ... }:
        {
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
      )
    ];
  };
  promTargets =
    (b.head (b.head res.out.nixos.nas.services.prometheus.scrapeConfigs).static_configs).targets;
in
{
  yen.page.standard-kits = {
    title = "Built-In Kits Catalog";
    section = yen.section.std;
    target = "docs/standard-kits.md";
    order = 50;
    summary = "Drop 9 zero-dependency kits from `std` into any fleet: sshd, borg, postgres, wireguard, monitoring, remote-builders, disko, facter, and homelab.";
    checks = {
      eval-ok = res.ok;
      nas-scrapes-both-hosts =
        b.elem "198.51.100.10:9100" promTargets && b.elem "198.51.100.20:9100" promTargets;
      nas-got-postgres-and-persist =
        res.out.nixos.nas.services.postgresql.enable
        && b.elem "/var/lib/postgresql" res.out.persist.nas
        && b.elem 5432 res.out.ports.nas;
      box-got-ssh-and-wg = b.elem 22 res.out.ports.box && b.elem 51820 res.out.ports.box;
    };
    body = ''
      The `std/` sub-flake ships 9 zero-dependency kits ready to drop into any fleet with `yen.assemblies`:

      ${d.table
        [ "Kit" "Roles" "What it wires automatically" ]
        [
          [
            "`std.kits.sshd`"
            "`server`"
            "Hardened OpenSSH daemon and TCP port `22`"
          ]
          [
            "`std.kits.borg`"
            "`server`, `client`"
            "Borg backup repository on server and scheduled client jobs"
          ]
          [
            "`std.kits.postgres`"
            "`server`, `client`"
            "PostgreSQL service, `/var/lib/postgresql` persistence, port `5432`, and client connection exports"
          ]
          [
            "`std.kits.wireguard`"
            "`peer`"
            "Full-mesh WireGuard peer lists and UDP port `51820`"
          ]
          [
            "`std.kits.monitoring`"
            "`server`, `agent`"
            "Prometheus server scraping every agent's IP:9100 automatically"
          ]
          [
            "`std.kits.remote-builders`"
            "`builder`, `client`"
            "Distributed Nix build machines wired from builder specs"
          ]
          [
            "`std.kits.disko`"
            "`target`"
            "Typed disk layouts (`single-ext4`, `btrfs-luks`, `zfs-mirror`) via checked refs"
          ]
          [
            "`std.kits.facter`"
            "`target`"
            "Per-host `nixos-facter` hardware report wiring"
          ]
          [
            "`std.kits.homelab`"
            "`hub`, `node`"
            "Bundle kit composing `sshd`, `borg`, `wireguard`, and `monitoring` via `parts`"
          ]
        ]
      }

      ## Wiring a full homelab + Postgres in 20 lines

      Here two assemblies configure OpenSSH, a WireGuard mesh, Borg backups, Prometheus scraping, and PostgreSQL across `nas` and `box` — without repeating a single IP address or port number:

      ${d.file ./_files/homelab.nix "modules/homelab.nix"}

      Notice Prometheus on `nas` automatically discovered both `198.51.100.10:9100` and `198.51.100.20:9100`, opened all required firewall ports, and registered `/var/lib/postgresql` and `/var/lib/prometheus2` in `persist`:

      ${d.output "nix eval .#nixos.nas (Prometheus + Postgres) + .#ports + .#persist" {
        prometheusTargets = promTargets;
        postgresEnabled = res.out.nixos.nas.services.postgresql.enable;
        inherit (res.out) ports persist;
      }}

      With `std.lib.firewallModule`, `std.lib.persistModule`, and `std.lib.nixos` wired in `flake.nix`, deploy with `sudo nixos-rebuild switch --flake .#nas`.

      Next, see everyday NixOS fleet patterns in [Scaling Across Hardware & Form Factors](/recipes/nixos-hosts-and-roles/).
    '';
  };
}
