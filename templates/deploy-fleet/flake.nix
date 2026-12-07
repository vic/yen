{
  description = "Multi-host NixOS deployment fleet with Tailscale, Caddy, kernel-balanced replicas, scoped Agenix secrets, Disko, and deploy-rs";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    agenix = {
      url = "github:ryantm/agenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    deploy-rs = {
      url = "github:serokell/deploy-rs";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    yen.url = "github:vic/yen";
    yen-std.url = "github:vic/yen?dir=std";
  };

  outputs =
    inputs:
    let
      flake = inputs.yen.mkFlake {
        inherit inputs;
        std = inputs.yen-std;
      } ./modules;
    in
    flake
    // inputs.yen-std.lib.deployRs {
      configurations = flake.nixosConfigurations;
      sshUser = "deploy";
      hostname = name: _: "prod-${name}";
      activate = cfg: inputs.deploy-rs.lib.${cfg.pkgs.stdenv.hostPlatform.system}.activate.nixos cfg;
    };
}
