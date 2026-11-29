# Std: Multi-platform targets — NixOS, nix-darwin, Home Manager, Kubernetes, and Terraform from one model.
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
      ./_files/machines.nix
      d.stdOut
    ];
  };
  cloudRes = yenPkg.eval ./_files/_non-nixos.nix;
  badCloud = yenPkg.eval [
    ./_files/_non-nixos.nix
    (
      { yen, ... }:
      {
        yen.service.checkout = {
          tier = yen.tier.prod;
          image = "ghcr.io/example/checkout:1.0";
          replicas = 1;
          port = 8443;
        };
      }
    )
  ];
in
{
  yen.page.machines-and-targets = {
    title = "NixOS, macOS, Kubernetes & Terraform";
    section = yen.section.std;
    target = "docs/machines-and-targets.md";
    order = 20;
    summary = "Drive NixOS servers, macOS laptops, standalone Home Manager, Kubernetes manifests, and Terraform JSON from one verified fleet.";
    checks = {
      eval-ok = res.ok;
      linux-and-mac-built =
        res.out.nixos.workstation.boot.loader.systemd-boot.enable
        && res.out.nixos.workstation.networking.hostName == "workstation"
        && res.out.darwin.book.homebrew.enable
        && res.out.darwin.book.networking.hostName == "book";
      standalone-home-built = res.out.home."alice@workstation".programs.git.enable;
      k8s-and-tf-ok =
        cloudRes.ok
        && cloudRes.out.k8s.api.kind == "Deployment"
        && cloudRes.out.k8s.api.spec.replicas == 3
        && cloudRes.out.tf.resource.aws_security_group.api.ingress.from_port == 443;
      prod-ha-enforced = !badCloud.ok && b.any (v: v.invariant == "prod-ha") badCloud.check.violations;
    };
    body = ''
      Most setups fragment across separate repos: one flake for NixOS, another for `nix-darwin`, a third for Home Manager, and hand-edited YAML/HCL for Kubernetes and Terraform.

      Because Yen core has zero NixOS dependencies, one typed inventory can emit **all** of them under the same whole-fleet checks.

      ## 1. NixOS, macOS, and standalone Home Manager (`std.modules.all`)

      `std.modules.machines` gives you `host` (Linux), `mac` (macOS), `guest` (MicroVM/container), `user`, and walled standalone `home`.
      Shared settings emitted to `os` forward automatically to both `nixos` and `darwin`:

      ${d.file ./_files/machines.nix "modules/machines.nix"}

      ${d.output "nix eval .#nixos + .#darwin + .#home" res.out}

      Wire those sinks to real flake outputs with `std.lib.nixos`, `std.lib.darwin`, and `std.lib.homeManager`, then activate with standard commands:

      ${d.sh ''
        sudo nixos-rebuild switch --flake .#workstation
        darwin-rebuild switch --flake .#book
        home-manager switch --flake .#alice@workstation
      ''}

      ## 2. Beyond NixOS: Kubernetes and Terraform together

      Add any cloud kind (`yen.kinds.service`), emit both a Kubernetes `Deployment` and a Terraform security group from the exact same typed record, and enforce a production HA rule (`replicas >= 2`):

      ${d.file ./_files/_non-nixos.nix "modules/cloud.nix"}

      Apply both directly from your terminal — if any production service drops below `2` replicas, Yen refuses to emit either manifest:

      ${d.sh ''
        nix eval .#yen.ok
        nix eval --json .#k8s.api | kubectl apply -f -
        nix eval --json .#tf > main.tf.json && terraform plan
      ''}

      ${d.output "nix eval --json .#k8s + .#tf" cloudRes.out}

      ## Built-in target builders in `std.lib`

      ${d.table
        [ "Builder" "Target output" ]
        [
          [
            "`std.lib.nixos` / `std.lib.darwin`"
            "`nixosConfigurations` and `darwinConfigurations`"
          ]
          [
            "`std.lib.homeManager` / `std.lib.hmIntoHost`"
            "Standalone `homeConfigurations` or embedded `home-manager.users.<name>`"
          ]
          [
            "`std.lib.microvmGuest`"
            "Embeds guest `nixos` modules into parent host `microvm.vms.<guest>`"
          ]
          [
            "`std.lib.k8s` / `std.lib.terranix` / `std.lib.nvf`"
            "Kubernetes (`nixidy`), Terraform (`terranix`), and Neovim (`nvf`)"
          ]
          [
            "`std.lib.deployRs` / `std.lib.colmena`"
            "Remote fleet deployment nodes"
          ]
          [
            "`std.lib.firewallModule` / `persistModule` / `nixpkgsModule`"
            "Converts resource sinks into real NixOS modules"
          ]
        ]
      }

      Next, see how user-level `unfree`, firewall ports, secrets, and persistence bubble automatically in [Bubbling `unfree`, Firewall, Secrets & Persist](/std/resources-protocol/).
    '';
  };
}
