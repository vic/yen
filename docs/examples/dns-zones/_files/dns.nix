# A DNS team ships the `zone` and `record` kinds. Other teams only add records.
{ yen, ... }:
let
  b = builtins;
in
{
  yen.kinds.rtype = { };
  yen.rtype.A = { };
  yen.rtype.CNAME = { };

  yen.kinds.zone = {
    fields.origin = yen.types.str;
    spawns = {
      record = yen.pointing yen.kinds.record.fields.zone yen.record;
      migration = yen.pointing yen.kinds.migration.fields.zone yen.migration;
    };
    sinks = {
      # Exactly one SOA, at most one mail policy, and one `$TTL`: the deepest emitter wins.
      soa.reduce = yen.reduce.one;
      mx.reduce = yen.reduce.maybe;
      ttl.reduce = yen.reduce.last;
      lines.reduce = yen.reduce.list;
      zonefile = {
        reduce = yen.reduce.list;
        into.out =
          {
            zone,
            soa,
            mx,
            ttl,
            lines,
            ...
          }:
          {
            zonefile.${zone.name} = [
              "$ORIGIN ${zone.origin}"
              "$TTL ${toString ttl}"
              "@ IN SOA ${soa}"
            ]
            ++ (if mx == null then [ ] else [ "@ IN MX ${mx}" ])
            ++ b.sort b.lessThan lines;
          };
      };
      # Hooks run later by the deploy tool, with its own arguments.
      hooks = {
        reduce = yen.reduce.list;
        into.out = { zone, hooks, ... }: { hooks.${zone.name} = hooks; };
      };
    };
  };
  yen.kinds.root.spawns.zone = _: yen.zone;

  yen.kinds.migration.fields.zone = yen.kinds.zone;

  # Every record under its canonical key, for tools outside Nix.
  yen.kinds.root.sinks.recordIndex = {
    reduce = yen.reduce.merge;
    into.out = { recordIndex, ... }: { inherit recordIndex; };
  };
  yen.aspects.record-index = {
    at = yen.kinds.record;
    recordIndex = { record, scope, ... }: { ${yen.refKey scope.ref} = record.zone.name; };
  };

  yen.kinds.record.fields = {
    zone = yen.kinds.zone;
    type = yen.kinds.rtype;
    address = yen.types.maybe yen.types.str;
    # Another record of the fleet by ref, or a name outside the fleet as text.
    target = yen.types.maybe yen.types.any;
  };

  # ── The DNS team's aspects ──
  yen.aspects.zone-defaults = {
    at = yen.kinds.zone;
    soa = "ns1.example.net. hostmaster.example.net. 1 7200 900 1209600 300";
    ttl = 3600;
    zonefile = [ ];
  };
  yen.aspects.migration-ttl = {
    at = yen.kinds.migration;
    ttl = 60;
  };
  yen.aspects.publish-hook = {
    at = yen.kinds.zone;
    # Without `yen.lit`, Yen would fill `zone` with this zone now; the deploy tool passes its own.
    hooks = yen.lit ({ zone, serial }: "nsupdate ${zone} serial ${toString serial}");
  };
  yen.aspects.a-record = {
    at = yen.kinds.record.where { type = yen.rtype.A; };
    # A missing address emits no line (`null` emits nothing); the error below reports it.
    lines =
      { record, ... }: if record.address == null then null else "${record.name} IN A ${record.address}";
    errors =
      { record, scope, ... }:
      if record.address == null then
        [
          (yen.err "dns" "${yen.renderKind scope.kind} `${record.name}` is an A record without an `address`")
        ]
      else
        [ ];
  };
  yen.aspects.cname-record = {
    at = yen.kinds.record.where { type = yen.rtype.CNAME; };
    lines =
      { record, ... }:
      "${record.name} IN CNAME ${if yen.isRef record.target then record.target.name else record.target}";
    errors =
      {
        record,
        zone,
        tree,
        ...
      }:
      (
        names: suffix:
        if
          !(yen.isRef record.target)
          && b.match ".*${suffix}" record.target != null
          && !(b.elem (b.head (b.split suffix record.target)) names)
        then
          [
            (yen.errWith "dns" "CNAME target `${record.target}` is not a record of this zone" {
              code = "unknown-record";
              near = yen.near (b.head (b.split suffix record.target)) names;
              fix = "point `target` at the record by ref, such as `yen.record.www`";
            })
          ]
        else
          [ ]
      )
        (map (r: r.name) (
          b.filter (r: (r.zone or null) != null && yen.same r.zone zone) (tree.instances yen.kinds.record)
        ))
        ".${zone.origin}";
  };

  # ── Records added by other teams ──
  yen.zone.example.origin = "example.com.";
  yen.zone.internal.origin = "corp.example.";
  yen.aspects.example-mail = {
    at = yen.zone.example;
    mx = "10 mail.example.net.";
  };
  yen.migration.move-to-new-lb.zone = yen.zone.example;

  yen.record.www = {
    zone = yen.zone.example;
    type = yen.rtype.A;
    address = "203.0.113.10";
  };
  yen.record.app = {
    zone = yen.zone.example;
    type = yen.rtype.CNAME;
    target = yen.record.www;
  };
  yen.record.status = {
    zone = yen.zone.example;
    type = yen.rtype.CNAME;
    target = "example.statuspage.io.";
  };
  yen.record.wiki = {
    zone = yen.zone.internal;
    type = yen.rtype.A;
    address = "10.0.0.5";
  };
}
