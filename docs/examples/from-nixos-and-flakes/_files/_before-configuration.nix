# Traditional NixOS configuration.nix (before moving to Yen)
{ pkgs, ... }:
{
  networking.hostName = "laptop";
  time.timeZone = "UTC";

  services.openssh.enable = true;
  networking.firewall.allowedTCPPorts = [ 22 ];

  users.users.alice = {
    isNormalUser = true;
    extraGroups = [ "wheel" ];
  };

  environment.systemPackages = [
    pkgs.git
    pkgs.curl
  ];

  system.stateVersion = "25.05";
}
