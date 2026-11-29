# Export firewall and persistence summaries for inspection (`nix eval --json .#firewall`).
{ yen, ... }:
{
  yen.kinds.host.sinks.firewall.into.out =
    { host, firewall, ... }:
    {
      firewall.${host.name} = firewall;
    };

  yen.kinds.host.sinks.persist.into.out =
    { host, persist, ... }:
    {
      persist.${host.name} = persist;
    };
}
