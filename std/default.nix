# Yen standard library: pure-Nix domain modules (`machines`, `resources`, `targets`) and generic kits.
# Zero external dependencies; usable both as a flake (`github:vic/yen?dir=std`) and directly via import.
yen:
let
  modules = {
    machines = ./modules/machines.nix;
    resources = ./modules/resources.nix;
    nixos = ./modules/nixos.nix;
    targets = import ./modules/targets.nix yen;
    all = {
      imports = [
        ./modules/machines.nix
        ./modules/resources.nix
      ];
    };
  };
  kits = {
    sshd = ./kits/sshd.nix;
    borg = ./kits/borg.nix;
    postgres = ./kits/postgres.nix;
    wireguard = ./kits/wireguard.nix;
    tailscale = ./kits/tailscale.nix;
    caddy = ./kits/caddy.nix;
    replicated = ./kits/replicated.nix;
    agenix = ./kits/agenix.nix;
    deploy-user = ./kits/deploy-user.nix;
    hardening = ./kits/hardening.nix;
    monitoring = ./kits/monitoring.nix;
    remote-builders = ./kits/remote-builders.nix;
    disko = ./kits/disko.nix;
    facter = ./kits/facter.nix;
    host-files = ./kits/host-files.nix;
    dotfiles = ./kits/dotfiles.nix;
    homelab = ./kits/homelab.nix;
  };
in
{
  inherit modules kits;
  lib = modules.targets;
}
