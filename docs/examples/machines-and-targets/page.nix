# Std: Multi-platform `std.modules.machines` (NixOS, Darwin, HM) AND beyond into Kubernetes & Terraform.
{
  yen,
  yenPkg,
  std,
  ...
}:
let
  d = yen.helpers.docs;
  platRes = yenPkg.eval [
    std.modules.machines
    ./_files/machines.nix
  ];
  cloudRes = yenPkg.eval ./_files/_non-nixos.nix;
in
{
  yen.page.machines-and-targets = {
    title = "NixOS, Darwin, Kubernetes & Terraform";
    section = yen.section.std;
    target = "docs/machines-and-targets.md";
    order = 20;
    summary = "Drive NixOS, nix-darwin, Home Manager, Kubernetes Deployments, and Terraform JSON from one verified fleet.";
    checks = {
      plat-ok = platRes.ok;
      workstation-got-os-only = platRes.out.nixosCount.workstation == 1;
      mac-got-os = platRes.out.darwinCount.book == 1;
      home-got-hm = platRes.out.homeCount."alice@workstation" == 1;
      cloud-k8s-and-tf-ok =
        cloudRes.ok
        && cloudRes.out.k8s.api.kind == "Deployment"
        && cloudRes.out.k8s.api.spec.replicas == 3
        && cloudRes.out.k8s.api.metadata.annotations."tls.example.com/mode" == "strict"
        && cloudRes.out.tf.resource.aws_security_group.api.ingress.from_port == 443;
    };
    body = ''
      Yen is not limited to NixOS.
      One typed fleet can configure Linux servers, macOS laptops, Home Manager profiles, Kubernetes manifests, and Terraform resources under the same verification rules.

      ## Multi-platform Nix (`std.modules.machines`)

      `std.modules.machines` models `host` (NixOS), `mac` (nix-darwin), `guest` (containers/VMs), and walled standalone `home` (`wall = true`) on one shared `machine` / `place` hierarchy:

      ${d.file ./_files/machines.nix "modules/machines.nix"}

      With `std.lib.{nixos,darwin,homeManager,hmIntoHost,microvmGuest}`, those sinks build real `nixosConfigurations`, `darwinConfigurations`, and `homeConfigurations`.
      Deploy each platform with its normal Nix tool:

      ${d.sh ''
        nix eval .#yen.ok
        sudo nixos-rebuild switch --flake .#workstation
        sudo darwin-rebuild switch --flake .#book
        home-manager switch --flake .#alice@workstation
      ''}

      Notice `workstation` received only its 1 shared `os` module because `home.wall` blocked `alice-hm`'s stray `nixos` emission:

      ${d.output "nix eval .#nixosCount + .#darwinCount + .#homeCount" platRes.out}

      ## Beyond NixOS: Kubernetes and Terraform together

      Declare `k8s` and `tf` sinks on a `service` kind.
      One aspect then generates both your Kubernetes `Deployment` and your Terraform `aws_security_group`, checked by `prod-ha`:

      ${d.file ./_files/_non-nixos.nix "modules/cloud.nix"}

      Verify the fleet and pipe the generated JSON directly into `kubectl` and `terraform` (or OpenTofu):

      ${d.sh ''
        nix eval .#yen.ok
        nix eval --json .#k8s.api | kubectl apply -f -
        nix eval --json .#tf > main.tf.json && terraform plan
      ''}

      ${d.output "nix eval --json .#k8s + .#tf" cloudRes.out}

      Next, see how cross-cutting resources bubble across hosts and users in [Shared Resources Protocol](/std/resources-protocol/).
    '';
  };
}
