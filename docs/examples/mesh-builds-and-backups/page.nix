# Recipe: connect machines with the `wireguard`, `remote-builders`, `borg`, and `monitoring` kits.
{
  yen,
  yenPkg,
  std,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  # Collect the resource sinks the kits emit, the way `std.lib.firewallModule` and `persistModule` would.
  resourcesOut =
    { yen, ... }:
    {
      yen.kinds.host.sinks = {
        firewall.into.out =
          { host, firewall, ... }:
          {
            udp.${host.name} = b.concatMap (r: r.udp or [ ]) firewall;
          };
        persist.into.out =
          { host, persist, ... }:
          {
            persist.${host.name} = b.concatMap (p: p.directories or [ ]) persist;
          };
      };
    };
  evalWith =
    extra:
    yenPkg.eval {
      args = {
        inherit std;
      };
      modules = [ ./_files/office.nix ] ++ extra;
    };
  res = evalWith [
    d.stdOut
    resourcesOut
  ];
  missing = evalWith [ ./_files/_missing-peer.nix ];
  inherit (res.out) nixos darwin;
  wg = host: nixos.${host}.networking.wireguard.interfaces.wg0;
  promTargets = (b.head (b.head nixos.gw.services.prometheus.scrapeConfigs).static_configs).targets;
  officeBuilder = {
    hostName = "203.0.113.2";
    system = "x86_64-linux";
    maxJobs = 16;
    speedFactor = 2;
    sshUser = "nixbuild";
    supportedFeatures = [ "big-parallel" ];
    sshKey = "/etc/nix/builder_ed25519";
  };
in
{
  yen.page.mesh-builds-and-backups = {
    title = "Mesh, Build Farm & Backups";
    section = yen.section.recipes;
    target = "docs/mesh-builds-and-backups.md";
    order = 35;
    summary = "Four kits connect an office: a WireGuard mesh named by refs, a shared Nix builder for Linux and macOS, Borg backups, and Prometheus metrics.";
    checks = {
      eval-ok = res.ok;
      builder-dials-gw-at-its-public-endpoint =
        (wg "builder").peers == [
          {
            publicKey = "gw-public-key";
            allowedIPs = [ "10.40.0.1/32" ];
            endpoint = "203.0.113.1:51820";
          }
        ];
      gw-listens-and-waits-for-builder =
        (wg "gw").listenPort == 51820
        &&
          (wg "gw").peers == [
            {
              publicKey = "builder-public-key";
              allowedIPs = [ "10.40.0.2/32" ];
            }
          ];
      only-the-listener-opens-udp = res.out.udp.gw == [ 51820 ] && res.out.udp.builder == [ ];
      missing-peer-entry-is-an-error =
        !missing.ok
        && b.any (
          e:
          e.error
          == "wireguard peer `builder` needs exactly one `settings.peers` entry with `machine` set to it"
        ) missing.errors;
      linux-and-mac-build-on-builder =
        nixos.gw.nix.buildMachines == [ officeBuilder ]
        && darwin.studio.nix.buildMachines == [ officeBuilder ];
      builder-trusts-only-the-ci-key =
        nixos.builder.users.users.nixbuild.openssh.authorizedKeys.keys
        == [ "ssh-ed25519 AAAAC3Nza-office-ci" ]
        && nixos.builder.nix.settings.trusted-users == [ "nixbuild" ];
      builder-backs-up-to-its-own-repo-on-gw =
        nixos.gw.services.borgbackup.repos.builder.path == "/srv/backups/builder"
        && nixos.builder.services.borgbackup.jobs.nightly.repo == "borg@203.0.113.1:/srv/backups/builder"
        && b.elem "/srv/backups" res.out.persist.gw;
      gw-scrapes-both-hosts =
        b.sort b.lessThan promTargets == [
          "203.0.113.1:9100"
          "203.0.113.2:9100"
        ];
    };
    body = ''
      Three machines share an office: a gateway `gw`, a build box `builder`, and a mac `studio`.
      Four assemblies connect them.
      Every peer, builder, and backup client is named by ref, so a renamed host is a type error, never a silent miss.

      ${d.file ./_files/office.nix "modules/office.nix"}

      ## WireGuard: every peer named by ref

      ${d.std.kits.wireguard} takes one `peers` entry per bound machine, with `machine = yen.host.<name>`.
      A peer with a `listenPort` exports an endpoint; peers without one dial out, so a host behind NAT still joins.
      Only `gw` opens UDP `51820`, because only `gw` listens and `openFirewall = true`:

      ${d.output "nix eval .#nixos.{gw,builder}.networking.wireguard.interfaces.wg0" {
        gw = wg "gw";
        builder = wg "builder";
        openUdp = res.out.udp;
      }}

      A bound machine without its own entry is an error, not an empty tunnel:

      ${d.file ./_files/_missing-peer.nix "modules/lab-vpn.nix"}

      ${d.output "nix eval --json .#yen.errors" (map (e: e.error) missing.errors)}

      ## One build box for NixOS and macOS

      ${d.std.kits.remote-builders} creates the `nixbuild` system user on the builder and trusts it.
      Clients write `nix.buildMachines` through the `os` sink, so the same entry reaches the NixOS gateway and the mac.
      `protocol` stays unset unless you set it, so Nix keeps its own default:

      ${d.output "nix eval .#darwin.studio.nix.buildMachines" darwin.studio.nix.buildMachines}

      ## Backups and metrics

      ${d.std.kits.borg} gives each client its own repository under `baseDir` and asks `persist` to keep it.
      ${d.std.kits.monitoring} points Prometheus on `gw` at the node exporter of every agent in the same assembly:

      ${d.output "nix eval .#nixos.gw.services.{borgbackup.repos,prometheus.scrapeConfigs}" {
        repos = nixos.gw.services.borgbackup.repos;
        job = nixos.builder.services.borgbackup.jobs.nightly;
        scrapeTargets = promTargets;
      }}

      Next, see how kits are written in [Kits & Assemblies](/std/kits-and-assemblies/).
    '';
  };
}
