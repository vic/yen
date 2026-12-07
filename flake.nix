{
  description = "Yen — pure-Nix reactive Datalog & Cycle.js configuration framework (zero dependencies)";

  outputs =
    _:
    let
      yen = import ./.;
    in
    # The flake exports the same API object as `import ./.` and the `yen` module argument.
    builtins.removeAttrs yen [ "loader" ]
    // {
      tests = import ./tests.nix;
      templates = {
        default = {
          path = ./templates/minimal;
          description = "Minimal Yen + std NixOS & Home Manager fleet";
        };
        minimal = {
          path = ./templates/minimal;
          description = "Minimal Yen + std NixOS & Home Manager fleet";
        };
        fleet = {
          path = ./templates/fleet;
          description = "Semantic multi-file NixOS & Home Manager fleet with user pools and separated Datalog access rules";
        };
        noflake = {
          path = ./templates/noflake;
          description = "Pure-Nix Yen fleet without flakes";
        };
        multi-platform = {
          path = ./templates/multi-platform;
          description = "Multi-platform NixOS + nix-darwin + walled standalone Home Manager fleet";
        };
        kits-homelab = {
          path = ./templates/kits-homelab;
          description = "Composable homelab kits & assemblies with pure-Nix Datalog invariants";
        };
        deploy-fleet = {
          path = ./templates/deploy-fleet;
          description = "Multi-host NixOS deployment fleet with Tailscale, Caddy, kernel-balanced replicas, scoped Agenix secrets, Disko, and deploy-rs";
        };
        non-nixos = {
          path = ./templates/non-nixos;
          description = "Non-NixOS typed service manifest generation in pure Yen";
        };
      };
    };
}
