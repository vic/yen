{ yen, ... }:
let
  b = builtins;
in
{
  # 1. Upward flow: user asks its parent host for docker
  yen.aspects.vic-needs-docker = {
    at = yen.user.vic;
    services = "docker";
  };

  # 2. Downward reaction: user reads parent host's reduced `services` sink
  yen.aspects.docker-alias = {
    at = yen.kinds.user;
    hm =
      { sinks, ... }:
      if b.elem "docker" sinks.services then { alias = "d=docker"; } else { };
  };

  # 3. Wall boundary: sandbox cannot leak `services` upward to `dev`
  yen.aspects.sandbox-try = {
    at = yen.kinds.sandbox;
    services = "blocked-daemon";
    notes = "isolated";
  };
}
