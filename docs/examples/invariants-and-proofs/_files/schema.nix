{
  yen,
  reduce,
  ...
}:
{
  yen.kinds.env = { };
  yen.env.prod = { };
  yen.env.dev = { };

  yen.kinds.host = {
    fields.env = yen.kinds.env;
    sinks.ports = {
      reduce = reduce.set;
      into.out =
        { host, ports, ... }:
        {
          ports.${host.name} = ports;
        };
    };
  };

  yen.kinds.root.spawns.host = _: yen.host;

  yen.aspects.debug = {
    at = yen.kinds.host.where { env = yen.env.dev; };
    ports = 9229;
  };

  # Pure-Nix Datalog invariant: production hosts must never activate `debug`
  yen.invariants.no-debug-in-prod =
    { H }:
    {
      bad = H;
      pos = [
        (yen.facts.host.env H yen.env.prod)
        (yen.facts.has yen.aspects.debug H)
      ];
    };
}
