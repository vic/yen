{
  yen,
  std,
  ...
}:
{
  imports = [ std.modules.all ];

  yen.host.box1.addr = "198.51.100.10";
  yen.host.box2.addr = "198.51.100.20";

  # Guests declare which host runs them (`on = yen.host.box1`); `std` spawns them underneath.
  yen.guest.api = {
    on = yen.host.box1;
    addr = "198.51.100.51";
  };

  yen.guest.pg = {
    on = yen.host.box1;
    addr = "198.51.100.52";
  };

  # Embed every guest's `nixos` modules into its parent host's `microvm.vms.<guest>`.
  yen.kinds.guest.sinks.nixos.intoParent.nixos = std.lib.microvmGuest {
    from = yen.kinds.guest.sinks.nixos;
  };
}
