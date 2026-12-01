# A rushed entry: short version, cpu as text, no health path, and a team where a kind belongs.
{ yen, ... }:
{
  yen.service.refunds = {
    team = yen.team.payments;
    version = "1.2";
    cpu = "half";
    configFile = ./checkout.toml;
    healthcheck.intervalSeconds = 5;
    startCommand = name: name;
  };
  yen.runbook.refunds-down = {
    forKind = yen.team.payments;
    ownerField = yen.kinds.service.fields.team;
    reportsTo = yen.kinds.service.sinks.manifest;
    remedy = yen.aspects.manifest;
    rollout = yen.kits.canary;
    keep = yen.kits.canary.roles.stable;
  };
}
