# A platform team's service catalog. Every field is typed, so a bad entry fails before deploy.
{ yen, ... }:
let
  b = builtins;
in
{
  yen.kinds.team = { };
  yen.team.payments = { };

  yen.kinds.service = {
    fields = {
      team = yen.kinds.team;
      version = yen.types.is (
        v: b.isString v && b.match "[0-9]+\\.[0-9]+\\.[0-9]+" v != null
      ) "a semver string like 1.4.2";
      cpu = yen.types.number;
      configFile = yen.types.path;
      labels = yen.types.opt yen.types.attrs { };
      env = yen.types.opt (yen.types.attrsOf yen.types.str) { };
      healthcheck = yen.types.record {
        path = yen.types.str;
        intervalSeconds = yen.types.opt yen.types.int 10;
      };
      startCommand = yen.types.functionTo yen.types.str;
      overlay = yen.types.maybe yen.types.rawFunction;
      vendorData = yen.types.opt yen.types.any null;
    };
    # Each service gets its members. A member's `roles` here add to the roles it has everywhere.
    spawns.member = _: { ana.roles = [ "on-call" ]; };
    sinks.manifest = {
      reduce = yen.reduce.merge;
      into.out =
        { service, manifest, ... }:
        {
          manifest.${service.name} = manifest;
        };
    };
  };
  yen.kinds.root.spawns.service = _: yen.service;

  yen.kinds.member.fields.roles = yen.types.combine yen.reduce.flat (
    yen.types.opt (yen.types.listOf yen.types.str) [ ]
  );
  yen.member.ana.roles = [ "developer" ];

  yen.service.checkout = {
    team = yen.team.payments;
    version = "2.3.0";
    cpu = 0.5;
    configFile = ./checkout.toml;
    labels.tier = "critical";
    env.CURRENCY = "EUR";
    healthcheck.path = "/healthz";
    startCommand = name: "${name} --config /etc/${name}.toml";
    overlay = _final: prev: { checkout = prev.hello; };
    vendorData.datadog.monitorId = 4711;
  };

  yen.aspects.manifest = {
    at = yen.kinds.service;
    manifest =
      { service, ... }:
      {
        inherit (service) version cpu env;
        command = service.startCommand service.name;
        # `record` checks fields but fills no defaults: read optional ones with `or`.
        probe = "${service.healthcheck.path} every ${
          toString (service.healthcheck.intervalSeconds or 10)
        }s";
        config = baseNameOf service.configFile;
        hasOverlay = service.overlay != null;
      };
  };
  yen.aspects.members = {
    at = yen.kinds.member;
    manifest =
      { member, ... }:
      {
        members.${member.name} = member.roles;
      };
  };

  # On-call runbooks point at model elements by ref. Rename one and the runbook fails to evaluate.
  yen.kits.canary.roles.stable = { };
  yen.kinds.runbook.fields = {
    forKind = yen.types.kind;
    ownerField = yen.types.field;
    reportsTo = yen.types.sink;
    remedy = yen.types.aspect;
    rollout = yen.types.kit;
    keep = yen.types.role;
  };
  yen.kinds.root.spawns.runbook = _: yen.runbook;
  yen.runbook.checkout-down = {
    forKind = yen.kinds.service;
    ownerField = yen.kinds.service.fields.team;
    reportsTo = yen.kinds.service.sinks.manifest;
    remedy = yen.aspects.manifest;
    rollout = yen.kits.canary;
    keep = yen.kits.canary.roles.stable;
  };
}
