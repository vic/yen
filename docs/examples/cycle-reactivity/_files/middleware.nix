{
  yen,
  cycle,
  ...
}:
{
  # Ordinary NixOS aspect written once — works on both bare hosts AND guests!
  yen.aspects.caddy = {
    at = yen.guest.api;
    nixos.services.caddy.enable = true;
    # Shift port +1000 cleanly for this guest without duplicating the aspect
    wrap = [
      (cycle.isolateSink yen.kinds.host.sinks.ports (_: p: p + 1000))
    ];
    cycle = _: {
      ports = 8080;
    };
  };
}
