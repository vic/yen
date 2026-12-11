# Std: build every flake output (NixOS, nix-on-droid, dev shells, per-system values) from sinks with `std.lib`.
{
  yen,
  yenPkg,
  std,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  # Stand-ins for flake inputs. Each builder returns the arguments Yen gave it, so the checks read them.
  pkgsFor = system: {
    inherit system;
    nixfmt = "nixfmt-${system}";
    git = "git";
  };
  inputs = {
    nixpkgs.lib.nixosSystem = args: { nixosSystem = args; };
    nixpkgs.legacyPackages = b.listToAttrs (
      map
        (s: {
          name = s;
          value = pkgsFor s;
        })
        [
          "x86_64-linux"
          "aarch64-linux"
          "aarch64-darwin"
        ]
    );
    nix-on-droid.lib.nixOnDroidConfiguration = args: { nixOnDroid = args; };
    devenv.lib.mkShell = args: { devenv = b.removeAttrs args [ "inputs" ]; };
  };
  res = yenPkg.eval {
    args = {
      inherit std inputs;
    };
    modules = [ ./_files/outputs.nix ];
  };
  edge = res.out.nixosConfigurations.edge.nixosSystem;
  phone = res.out.nixOnDroidConfigurations.phone.nixOnDroid;
  shellOf = system: res.out.devShells.${system}.default.devenv;
  # Each module wraps one emitted value; apply it to stub module arguments to read it.
  unwrap =
    m: (x: if b.isFunction x then x { pkgs = pkgsFor "x86_64-linux"; } else x) (b.head m.imports);
  edgeSettings = b.foldl' (acc: m: acc // ((unwrap m).nix.settings or { })) { } edge.modules;
in
{
  yen.page.flake-outputs = {
    title = "Every Flake Output from Sinks";
    section = yen.section.std;
    target = "docs/flake-outputs.md";
    order = 25;
    summary = "Turn sinks into `nixosConfigurations`, any other system builder, dev shells, and per-system values, and wire binary caches into every host.";
    checks = {
      eval-ok = res.ok;
      edge-builds-for-its-own-system = edge.system == "x86_64-linux";
      edge-trusts-the-team-cache =
        edgeSettings.extra-substituters == [ "https://cache.example.org" ]
        &&
          edgeSettings.extra-trusted-public-keys == [
            "cache.example.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
          ];
      phone-gets-aarch64-pkgs-and-its-module =
        phone.pkgs.system == "aarch64-linux" && b.length phone.modules == 1;
      one-dev-shell-per-workstation-system =
        b.attrNames res.out.devShells == [
          "aarch64-darwin"
          "x86_64-linux"
        ]
        && (shellOf "aarch64-darwin").pkgs.system == "aarch64-darwin"
        && b.length (shellOf "x86_64-linux").modules == 1;
      formatter-keyed-by-system-name =
        res.out.formatter == {
          x86_64-linux = "nixfmt-x86_64-linux";
          aarch64-darwin = "nixfmt-aarch64-darwin";
        };
    };
    body = ''
      A flake exposes more than NixOS machines: phones, dev shells, formatters.
      For standard NixOS, Darwin, and Home Manager fleets, importing ${d.std.modules.nixos} in your modules directory wires `nixosConfigurations`, `homeConfigurations`, `darwinConfigurations`, and `yen.helpers.pkgsFor` automatically.
      For custom targets or explicit wiring, each output is a sink, and one ${d.std.lib.mkSystem}-style call turns the sink into the flake output.
      The builder function always comes from your inputs, so `std` pins no nixpkgs, nix-on-droid, or devenv version.

      ${d.file ./_files/outputs.nix "modules/outputs.nix"}

      ## NixOS hosts and binary caches

      ${d.std.lib.nixos} calls `nixosSystem` once per host with the modules of its `nixos` sink and its own `system`.
      ${d.std.lib.cachesModule} adds one more module to that list: the `caches` entries become `nix.settings`.

      ${d.output "nix.settings of nixosConfigurations.edge" edgeSettings}

      ## Any other system builder

      ${d.std.lib.mkSystem} is the general form.
      Give it the sink, the builder, the flake output name, and optionally a `pkgs` per system.
      Here the Android phone becomes `nixOnDroidConfigurations.phone` with `aarch64-linux` packages, its kind default:

      ${d.output "arguments given to nixOnDroidConfiguration" {
        pkgs = phone.pkgs.system;
        modules = b.length phone.modules;
      }}

      ## Dev shells and per-system values

      ${d.std.lib.devshell} builds `devShells.<system>.default` for each instance of a kind that has a `system`.
      Here each workstation kind instance gets one shell, and every aspect at `yen.kinds.workstation` adds its tools.
      ${d.std.lib.perSystem} covers outputs that need no sink: it keys a value by system name.

      ${d.output "nix eval .#devShells --apply builtins.attrNames + .#formatter" {
        devShells = b.attrNames res.out.devShells;
        inherit (res.out) formatter;
      }}

      Next, see the generic kits that feed these sinks in [Built-In Kits Catalog](/std/standard-kits/).
    '';
  };
}
