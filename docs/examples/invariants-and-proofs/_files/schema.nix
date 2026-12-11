{
  yen,
  std,
  ...
}:
{
  imports = [ std.modules.all ];

  yen.kinds.env = { };
  yen.env.prod = { };
  yen.env.dev = { };

  yen.kinds.host.fields = {
    env = yen.types.opt yen.kinds.env yen.env.dev;
    debug = yen.types.opt yen.types.bool false;
  };

  yen.aspects.debug-port = {
    at = yen.kinds.host.where { debug = true; };
    firewall.tcp = [ 9229 ];
    # Inline aspect invariant with custom `message`: travels right alongside the feature!
    invariant =
      { H }:
      {
        bad = H;
        message = "debug-port must never run on production hosts";
        pos = [
          (yen.facts.has yen.aspects.debug-port H)
          (yen.facts.host.env H yen.env.prod)
        ];
      };
  };

  # Rule 1: Production hosts may never enable debug mode.
  yen.invariants.no-debug-in-prod =
    { H }:
    {
      bad = H;
      message = "production hosts cannot enable debug mode";
      pos = [
        (yen.facts.host.env H yen.env.prod)
        (yen.facts.host.debug H true)
      ];
    };

  # Rule 2: No two hosts may share the same IP address.
  yen.invariants.unique-ip =
    {
      A,
      B,
      IP,
    }:
    {
      bad = A;
      pos = [
        (yen.facts.host.addr A IP)
        (yen.facts.host.addr B IP)
      ];
      when = [ (A.neq B) ];
    };
}
