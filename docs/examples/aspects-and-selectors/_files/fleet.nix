{
  yen,
  std,
  types,
  ...
}:
{
  imports = [ std.modules.all ];

  yen.kinds.cluster.fields.region = types.str;

  yen.kinds.host.fields = {
    cluster = types.maybe yen.kinds.cluster;
    db = types.maybe yen.kinds.host;
  };

  yen.cluster.eu.region = "eu-central";

  yen.host.db1 = {
    cluster = yen.cluster.eu;
    addr = "198.51.100.10";
  };

  yen.host.app1 = {
    cluster = yen.cluster.eu;
    addr = "198.51.100.11";
    db = yen.host.db1;
  };

  # Opt `app1` out of automatic telemetry without editing the telemetry feature.
  yen.host.app1.drop = [ yen.aspects.telemetry ];
}
