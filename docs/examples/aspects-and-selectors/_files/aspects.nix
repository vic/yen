{
  yen,
  at,
  ...
}:
{
  # Reverse-ref join: match any host pointed to as `primary` by a prod host
  yen.aspects.is-primary = {
    at = at.all [
      yen.kinds.host
      (at.targetOf yen.kinds.host.fields.primary (at.under (yen.kinds.cluster.where { prod = true; })))
    ];
    roles = "primary";
    use = [ yen.aspects.backups ];
  };

  # Forward-ref hop: match hosts whose `primary` field points at a host
  yen.aspects.is-client = {
    at = at.via yen.kinds.host.fields.primary yen.kinds.host;
    roles = "client";
  };

  # Pulled in by `use` above, no `at` needed of its own
  yen.aspects.backups.roles = "backed-up";
}
