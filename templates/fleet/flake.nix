{
  description = "Semantic multi-file NixOS and Home Manager fleet powered by Yen";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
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
      std = inputs.yen-std;
    } ./modules;
}
