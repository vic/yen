# `std.modules.nixos` handles NixOS, embedded Home Manager, and firewall wiring automatically.
# Contextual `into` exports a `workstationFirewall` summary only for `workstation = true` hosts.
{ yen, ... }:
{
  yen.kinds.host.sinks.firewall.into.out = {
    at = yen.kinds.host.where { workstation = true; };
    emit =
      { host, firewall, ... }:
      {
        workstationFirewall.${host.name} = firewall;
      };
  };
}
