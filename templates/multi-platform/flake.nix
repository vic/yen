{
  description = "Multi-platform Yen fleet (NixOS + nix-darwin + walled standalone Home Manager)";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    yen.url = "github:vic/yen";
    yen-std.url = "github:vic/yen?dir=std";
  };

  outputs =
    inputs:
    inputs.yen.mkFlake {
      inherit inputs;
      inherit (inputs.nixpkgs) lib;
    } ./modules;
}
