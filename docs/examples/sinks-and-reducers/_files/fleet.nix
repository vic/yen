{
  yen,
  std,
  reduce,
  ...
}:
let
  b = builtins;
in
{
  imports = [ std.modules.all ];

  # Add two custom typed sinks onto standard `host`.
  yen.kinds.host.sinks = {
    # Keyed registry: two services claiming the same name fail closed (`key-conflict`).
    endpoints = {
      reduce = reduce.keyed (e: e.name);
      into.out =
        { host, endpoints, ... }:
        if endpoints == { } then { } else { endpoints.${host.name} = endpoints; };
    };
    # Raw sink: functions are stored untouched (just like Nixpkgs overlays).
    overlays = {
      raw = true;
      reduce = reduce.list;
      into.out =
        { host, overlays, ... }:
        if overlays == [ ] then { } else { overlayCount.${host.name} = b.length overlays; };
    };
  };

  yen.host.web.addr = "198.51.100.20";
}
