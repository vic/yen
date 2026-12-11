# Std: Catalog of all 17 generic, unopinionated kits shipped in `std/kits/`.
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
    summary = "Compose 17 generic, zero-dependency kits from std without opinionated settings that conflict with your NixOS configuration.";
    checks = {
      eval-ok = res.ok;
      nas-scrapes-both-hosts =
        b.elem "198.51.100.10:9100" promTargets && b.elem "198.51.100.20:9100" promTargets;
      nas-got-postgres-and-persist =
        res.out.nixos.nas.services.postgresql.enable
        && b.elem "/var/lib/postgresql" res.out.persist.nas
        && b.elem 5432 res.out.ports.nas;
      firewall-stayed-opt-in-for-prometheus = !(b.elem 9090 res.out.ports.nas);
    };
    body = ''
      The `std/` sub-flake ships **17 generic, zero-dependency kits**.
      Every kit follows strict user-safety rules: defaults use `lib.mkDefault`, firewall ports stay closed until you set `openFirewall = true`, and disk/key kits never hardcode device paths or synthesize placeholder keys.
      Four core kits (`sshd`, `postgres`, `caddy`, `tailscale`) also expose typed `slots` with sensible ${d.std.modules.all} defaults, so you can rebind them to custom sinks with `.bind { nixos = ...; firewall = ...; }`.

      ${d.table
        [ "Kit" "Roles" "What it wires" ]
        [
          [
            "${d.std.kits.sshd}"
            "`server`"
            "Enables OpenSSH with optional port, custom `settings`, and opt-in `openFirewall`"
          ]
          [
            "${d.std.kits.borg}"
            "`server`, `client`"
            "BorgBackup repos and client jobs wired via peer exports (no forced SSH or surprise paths)"
          ]
          [
            "${d.std.kits.postgres}"
            "`server`, `client`"
            "PostgreSQL service, peer exports (`host`, `port`, `databases`), persistence, and opt-in `openFirewall`"
          ]
          [
            "${d.std.kits.wireguard}"
            "`peer`"
            "Valid non-overlapping WireGuard peer mesh from typed per-peer `tunnelIp` and `publicKey` records (NAT-safe)"
          ]
          [
            "${d.std.kits.tailscale}"
            "`peer`"
            "Tailscale/Headscale mesh wiring with opt-in UDP firewall, trusted interface, and MagicDNS exports"
          ]
          [
            "${d.std.kits.caddy}"
            "`edge`, `backend`"
            "Caddy TLS reverse proxy with locality-aware routing, port claims, and opt-in HTTP/HTTPS firewall"
          ]
          [
            "${d.std.kits.replicated}"
            "`worker`"
            "Replicated systemd or OCI container workloads with contiguous port claims and kernel `nftables` balancing"
          ]
          [
            "${d.std.kits.agenix}"
            "`host`, `vault`"
            "Topology-scoped Agenix wiring deriving per-secret recipients from consumer machines"
          ]
          [
            "${d.std.kits.deploy-user}"
            "`target`"
            "Dedicated non-`wheel` deploy SSH user with scoped passwordless `activate-rs` sudo"
          ]
          [
            "${d.std.kits.hardening}"
            "`machine`"
            "Opt-in server hardening (IMDS blocking, encrypted-swap check, sysctl, zram, and `denyPublicTcp`)"
          ]
          [
            "${d.std.kits.monitoring}"
            "`server`, `agent`"
            "Prometheus server scraping every agent's IP:port automatically with opt-in `openFirewall`"
          ]
          [
            "${d.std.kits.remote-builders}"
            "`builder`, `client`"
            "Cross-platform Nix distributed builds (`nixos` builders, `os` clients for Linux and macOS)"
          ]
          [
            "${d.std.kits.disko}"
            "`machine`"
            "Layout-agnostic Disko wiring importing each host's own disko file without imposing any disk layout"
          ]
          [
            "${d.std.kits.facter}"
            "`machine`"
            "Attaches per-host `nixos-facter` JSON report paths when present (optional `strict = true`)"
          ]
          [
            "${d.std.kits.host-files}"
            "`machine`"
            "Auto-imports existing per-host Nix files (such as `hardware-configuration.nix`) from a directory"
          ]
          [
            "${d.std.kits.dotfiles}"
            "`user`"
            "Validates declared `dots` paths at eval time and switches cleanly between store copies and live symlinks"
          ]
          [
            "${d.std.kits.homelab}"
            "`hub`, `node`"
            "Bundle kit composing ${d.std.kits.sshd}, ${d.std.kits.borg}, and ${d.std.kits.monitoring} via `parts`"
          ]
        ]
      }

      ## Wiring a homelab and PostgreSQL in 20 lines

      Here two assemblies wire OpenSSH, Borg backups, Prometheus scraping, and PostgreSQL across `nas` and `box`:

      ${d.file ./_files/homelab.nix "modules/homelab.nix"}

      Prometheus on `nas` automatically discovers both `198.51.100.10:9100` and `198.51.100.20:9100`, persistence collects `/srv/borg`, `/var/lib/postgresql`, and `/var/lib/prometheus2`, and only explicitly opted-in firewall ports (`5432`) open:

      ${d.output "nix eval .#nixos.nas (Prometheus + Postgres) + .#ports + .#persist" {
        prometheusTargets = promTargets;
        postgresEnabled = res.out.nixos.nas.services.postgresql.enable;
        inherit (res.out) ports persist;
      }}

      With ${d.std.modules.nixos} (or explicit ${d.std.lib.firewallModule}, ${d.std.lib.persistModule}, and ${d.std.lib.nixos}) wired in `flake.nix`, deploy with `sudo nixos-rebuild switch --flake .#nas`.

      Every role, setting, default, and export of these kits is listed in [Std Kits Reference](/reference/std-kits-reference/).

      See [Mesh Deployment, Replicas & Scoped Secrets](/recipes/deploy-a-mesh-fleet/) for the deployment kits together, or everyday NixOS fleet patterns in [Scaling Across Hardware & Form Factors](/recipes/nixos-hosts-and-roles/).
    '';
  };
}
