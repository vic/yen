{
  yen,
  std,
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
      reduce = yen.reduce.keyed (e: e.name);
      into.out =
        { host, endpoints, ... }:
        if endpoints == { } then { } else { endpoints.${host.name} = endpoints; };
    };
    # Raw sink: functions are stored untouched (just like Nixpkgs overlays).
    overlays = {
      raw = true;
      reduce = yen.reduce.list;
      into.out =
        { host, overlays, ... }:
        if overlays == [ ] then { } else { overlayCount.${host.name} = b.length overlays; };
    };
    # Deep-merge sink: merges nested attrsets and concatenates lists (`yen.reduce.deepMerge`).
    deepConfig = {
      reduce = yen.reduce.deepMerge;
      # Contextual `into`: only emit `deepConfig` to `out` for server hosts (`workstation = false`).
      into.out = {
        at = yen.kinds.host.where { workstation = false; };
        emit =
          { host, deepConfig, ... }:
          if deepConfig == { } then { } else { deepConfig.${host.name} = deepConfig; };
      };
    };
    # Callable sink evaluated with `yen.reduce.evalWith` (leaves plain strings untouched).
    banner = {
      raw = true;
      reduce = yen.reduce.maybe;
      into.out =
        { host, banner, ... }:
        if banner == null then
          { }
        else
          { banner.${host.name} = yen.reduce.evalWith { hostName = host.name; } banner; };
    };
  };

  # Child sink forwarding upward via `intoParent` while reading `parent` in `sources`.
  yen.kinds.user.sinks.userTag = {
    reduce = yen.reduce.maybe;
    intoParent.endpoints =
      {
        user,
        parent,
        userTag,
        ...
      }:
      if userTag == null then
        { }
      else
        {
          "${user.name}-on-${parent.name}".port = userTag;
        };
  };

  yen.user.alice = { };
  yen.host.web = {
    addr = "198.51.100.20";
    users = [ yen.user.alice ];
  };
  yen.host.laptop = {
    addr = "198.51.100.30";
    workstation = true;
  };
}
