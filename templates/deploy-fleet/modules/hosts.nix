# Machines and base OS defaults for the deployment fleet.
{
  inputs,
  yen,
  ...
}:
{
  imports = [
    inputs.yen-std.modules.all
    inputs.yen-std.kits.tailscale
    inputs.yen-std.kits.caddy
    inputs.yen-std.kits.replicated
    inputs.yen-std.kits.postgres
    inputs.yen-std.kits.agenix
    inputs.yen-std.kits.deploy-user
    inputs.yen-std.kits.hardening
    inputs.yen-std.kits.disko
    inputs.yen-std.kits.sshd
  ];

  yen.host.db = {
    addr = "prod-db";
    system = yen.system.x86_64-linux;
  };

  yen.host.app = {
    addr = "prod-app";
    system = yen.system.x86_64-linux;
  };

  yen.host.edge = {
    addr = "prod-edge";
    system = yen.system.x86_64-linux;
  };

  yen.aspects.cloud-base = {
    at = yen.kinds.host;
    nixos =
      { lib, ... }:
      {
        system.stateVersion = "25.05";
        services.openssh.openFirewall = lib.mkDefault false;
        boot.loader.grub = {
          enable = lib.mkDefault true;
          devices = lib.mkDefault [ "nodev" ];
          efiSupport = lib.mkDefault true;
          efiInstallAsRemovable = lib.mkDefault true;
        };
      };
  };

  yen.aspects.podman-host = {
    at = yen.host.app;
    nixos =
      { lib, ... }:
      {
        virtualisation.podman.enable = lib.mkDefault true;
        virtualisation.oci-containers.backend = lib.mkDefault "podman";
      };
  };
}
