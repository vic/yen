# One flake: a NixOS server, an Android phone, dev shells per system, a formatter, and a team cache.
{
  inputs,
  yen,
  std,
  ...
}:
{
  imports = [ std.modules.all ];

  yen.host.edge.system = yen.system.x86_64-linux;
  yen.android.phone = { };

  # Every NixOS host trusts the team cache. `cachesModule` turns the `caches` sink into `nix.settings`.
  yen.aspects.team-cache = {
    at = yen.kinds.host;
    caches = {
      url = "https://cache.example.org";
      publicKey = "cache.example.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY=";
    };
  };
  yen.kinds.host.sinks.caches.into.nixos = std.lib.cachesModule {
    from = yen.kinds.machine.sinks.caches;
  };

  yen.kinds.host.sinks.nixos.into.out = std.lib.nixos {
    from = yen.kinds.host.sinks.nixos;
    builder = inputs.nixpkgs.lib.nixosSystem;
  };

  # Any other system builder: name its flake output and pass its function.
  yen.aspects.phone-tools = {
    at = yen.kinds.android;
    droid =
      { pkgs, ... }:
      {
        environment.packages = [ pkgs.git ];
      };
  };
  yen.kinds.android.sinks.droid.into.out = std.lib.mkSystem {
    from = yen.kinds.android.sinks.droid;
    builder = inputs.nix-on-droid.lib.nixOnDroidConfiguration;
    output = "nixOnDroidConfigurations";
    pkgs = system: inputs.nixpkgs.legacyPackages.${system};
  };

  # One dev shell per workstation system; aspects add tools to every shell.
  yen.kinds.workstation = {
    fields.system = yen.kinds.system;
    sinks.devshell = {
      reduce = yen.reduce.modules;
      into.out = std.lib.devshell {
        from = yen.kinds.workstation.sinks.devshell;
        mkShell = args: inputs.devenv.lib.mkShell (args // { inherit inputs; });
        pkgs = system: inputs.nixpkgs.legacyPackages.${system};
      };
    };
  };
  yen.kinds.root.spawns.workstation = _: yen.workstation;
  yen.workstation.linux.system = yen.system.x86_64-linux;
  yen.workstation.mac.system = yen.system.aarch64-darwin;
  yen.aspects.project-tools = {
    at = yen.kinds.workstation;
    devshell =
      { pkgs, ... }:
      {
        packages = [ pkgs.nixfmt ];
      };
  };

  # Plain per-system outputs: `perSystem` keys the attrset by system name.
  yen.aspects.formatter = {
    at = yen.root;
    out.formatter = std.lib.perSystem [
      yen.system.x86_64-linux
      yen.system.aarch64-darwin
    ] (name: _: inputs.nixpkgs.legacyPackages.${name}.nixfmt);
  };
}
