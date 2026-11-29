# Wire sinks to real NixOS and embedded Home Manager flake outputs.
{
  inputs,
  yen,
  std,
  at,
  ...
}:
{
  yen.kinds.user.sinks.hm.intoParent.nixos = std.lib.hmIntoHost {
    from = yen.kinds.user.sinks.hm;
  };

  yen.kinds.host.sinks.firewall.into.nixos = std.lib.firewallModule {
    from = yen.kinds.machine.sinks.firewall;
  };

  yen.kinds.host.sinks.nixos.into.out = std.lib.nixos {
    from = yen.kinds.host.sinks.nixos;
    builder = inputs.nixpkgs.lib.nixosSystem;
  };

  yen.aspects.hm-module = {
    at = yen.kinds.host.where { users = at.nonEmpty; };
    nixos = inputs.home-manager.nixosModules.home-manager;
  };
}
