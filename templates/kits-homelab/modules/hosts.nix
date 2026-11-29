# Machines in the homelab fleet.
{
  inputs,
  yen,
  ...
}:
{
  imports = [
    inputs.yen-std.modules.all
    inputs.yen-std.kits.homelab
    inputs.yen-std.kits.postgres
  ];

  yen.host.nas = {
    addr = "198.51.100.10";
    system = yen.system.x86_64-linux;
  };

  yen.host.worker = {
    addr = "198.51.100.11";
    system = yen.system.x86_64-linux;
  };
}
