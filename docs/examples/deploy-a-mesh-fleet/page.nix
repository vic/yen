# Recipe: mesh deployment with Tailscale, Caddy, kernel-balanced replicas, hardening, and scoped Agenix secrets.
{
  yen,
  yenPkg,
  std,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  evalWith =
    extra:
    yenPkg.eval {
      args = {
        inherit std;
      };
      modules = [ ./_files/fleet.nix ] ++ extra;
    };
  res = evalWith [
    d.stdOut
    (
      { yen, ... }:
      {
        yen.kinds.host.sinks = {
          firewall.into.out =
            { host, sinks, ... }:
            {
              fw.${host.name} =
                (std.lib.firewallModule { from = yen.kinds.machine.sinks.firewall; } { inherit sinks; })
                .networking.firewall;
            };
          ports.into.out =
            { host, ports, ... }:
            {
              ports.${host.name} = map (p: "${toString p.port}/${p.proto} (${p.owner})") ports;
            };
        };
      }
    )
  ];
  clash = evalWith [ ./_files/_port-clash.nix ];
  leak = evalWith [ ./_files/_public-leak.nix ];
  missingKey = evalWith [ ./_files/_missing-key.nix ];
  appNixos = res.out.nixos.app;
  edgeCaddy = res.out.nixos.edge.services.caddy.virtualHosts."app.example.org".extraConfig;
in
{
  yen.page.deploy-a-mesh-fleet = {
    title = "Mesh Deployment, Replicas & Scoped Secrets";
    section = yen.section.recipes;
    target = "docs/deploy-a-mesh-fleet.md";
    order = 37;
    summary = "Wire a 3-node NixOS fleet over Tailscale with Caddy ingress, kernel nftables replica balancing, topology-scoped Agenix recipients, and security guardrails.";
    checks = {
      eval-ok = res.ok;
      caddy-uses-loopback-locally-and-mesh-remotely =
        b.match ".*reverse_proxy http://127\\.0\\.0\\.1:8080.*" edgeCaddy != null
        && b.match ".*reverse_proxy http://prod-app:3000.*" edgeCaddy != null
        && b.match ".*uri strip_prefix /api.*" edgeCaddy != null;
      replicated-created-units-containers-and-nftables =
        appNixos.systemd.services ? api-1
        && appNixos.systemd.services ? api-3
        && appNixos.virtualisation.oci-containers.containers ? files-1
        && appNixos.virtualisation.oci-containers.containers ? files-2
        && appNixos.networking.nftables.tables ? yen_lb_api
        && appNixos.networking.nftables.tables ? yen_imds_block;
      agenix-scoped-recipients-and-pending-edge =
        res.out.agenixRecipients."postgres-creds.age".publicKeys == [
          "ssh-ed25519 operator-key"
          "ssh-ed25519 app-host-key"
          "ssh-ed25519 db-host-key"
        ]
        &&
          res.out.agenixRecipients."jwt.age".publicKeys == [
            "ssh-ed25519 operator-key"
            "ssh-ed25519 app-host-key"
          ]
        && res.out.agenixPendingHosts == [ "edge" ];
      port-clash-caught-before-build =
        !clash.ok && b.any (e: (e.code or "") == "port-conflict") clash.errors;
      public-tcp-on-internal-host-refused =
        !leak.ok && b.any (e: b.match ".*denyPublicTcp.*" e.error != null) leak.errors;
      missing-host-key-caught-when-required =
        !missingKey.ok && b.any (e: b.match ".*hostKeys.*" e.error != null) missingKey.errors;
    };
    body = ''
      Six kits compose an end-to-end NixOS deployment stack with zero runtime control plane:

      - ${d.std.kits.tailscale} forms a private WireGuard mesh and trusts `tailscale0` in ${d.std.lib.firewallModule}.
      - ${d.std.kits.deploy-user} creates a non-`wheel` deploy account whose `sudo` rule allows only `deploy-rs` activation.
      - ${d.std.kits.hardening} adds cloud IMDS (`169.254.169.254`) `nftables` drops, encrypted-swap checks, kernel network sysctl, `zramSwap`, and `denyPublicTcp`.
      - ${d.std.kits.replicated} scales systemd units and Podman containers across `basePort .. basePort + replicas - 1` with kernel `nftables` round-robin balancing (`numgen inc mod N`) and ${d.std.sinks.machine.ports} collision checks.
      - ${d.std.kits.caddy} turns backend route declarations into `services.caddy` config using `127.0.0.1` for co-located backends and mesh names for remote hosts.
      - ${d.std.kits.agenix} derives per-secret `publicKeys` from the machines consuming each secret on ${d.std.sinks.machine.secrets} and lists hosts still awaiting bootstrap.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      ## Locality-aware Caddy & kernel replica balancing

      `edge` proxies `/api/*` and `/files/*` across the mesh to `prod-app` (`3000` and `5000`), while the co-located `web` service resolves directly to `127.0.0.1:8080`:

      ${d.output "nix eval .#nixos.edge.services.caddy + .#nixos.app.networking.nftables" {
        caddyExtraConfig = edgeCaddy;
        nftablesTables = b.attrNames appNixos.networking.nftables.tables;
        systemdReplicas = b.attrNames appNixos.systemd.services;
        ociReplicas = b.attrNames appNixos.virtualisation.oci-containers.containers;
      }}

      ## Topology-scoped Agenix recipients & pending hosts

      `db` receives `postgres-creds.age`, `app` receives both secrets, and `edge` appears in `agenixPendingHosts` until its Day-0 host key is recorded:

      ${d.output "nix eval --json .#agenixRecipients + .#agenixPendingHosts" {
        inherit (res.out) agenixRecipients agenixPendingHosts;
      }}

      ## Fail-closed checks before `nixos-rebuild`

      Three mistakes are caught at Yen evaluation time without running NixOS `evalModules`:

      1. **Port collision (`_port-clash.nix`)**: claiming `3001` on `app` conflicts with `api` (`3000..3002`).
      2. **Accidental public port (`_public-leak.nix`)**: opening `5432/tcp` on `db` triggers `denyPublicTcp`.
      3. **Missing host key (`_missing-key.nix`)**: setting `requireKey = true` on `edge` flags the unregistered host key.

      ${d.output "nix eval --json .#yen.errors (port clash + public leak)" {
        portClash = map (e: e.error) clash.errors;
        publicLeak = map (e: e.error) leak.errors;
        missingKey = map (e: e.error) missingKey.errors;
      }}

      ## Day-0 bootstrap with Disko, `nixos-anywhere`, and `deploy-rs`

      Start directly from the [`deploy-fleet`](${d.src "templates/deploy-fleet/"}) starter template, which wires ${d.std.kits.disko} and ${d.std.lib.deployRs} alongside the kits above:

      ${d.sh ''
        nix flake init -t github:vic/yen#deploy-fleet
        nix eval .#yen.ok
        nix eval --json .#agenixRecipients
        # Day 0: inject generated host key & partition with Disko
        nixos-anywhere --flake .#edge --extra-files ./extra-files root@<rescue-ip>
        # Day 2+: deploy over Tailscale with automatic rollback
        deploy .#edge
      ''}

      Next, explore all 17 built-in kits in [Built-In Kits Catalog](/std/standard-kits/).
    '';
  };
}
