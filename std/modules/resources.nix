# Standard Resource Protocol (`yen.std.modules.resources`):
# Composable typed sinks for persist/cache, secrets, firewall, services, unfree/insecure,
# binary caches, raw overlays (`raw = true`), homebrew, liveLinks, and agentExtensions.
{
  yen,
  ...
}:
let
  b = builtins;

  isWildcardBind = bind: bind == "" || bind == "0.0.0.0" || bind == "::" || bind == "[::]";

  normPortEntry = e: v: {
    inherit (v) port;
    proto = v.proto or "tcp";
    bind = v.bind or "0.0.0.0";
    owner = v.owner or e.origin;
    inherit (e) origin;
  };

  portsOverlap =
    lhs: rhs:
    lhs.proto == rhs.proto
    && lhs.port == rhs.port
    && (isWildcardBind lhs.bind || isWildcardBind rhs.bind || lhs.bind == rhs.bind)
    && !(lhs.owner == rhs.owner && lhs.origin == rhs.origin);

  collectPairErrors =
    entries:
    if entries == [ ] then
      [ ]
    else
      (
        head: tail:
        b.concatMap (
          other:
          if portsOverlap head other then
            [
              (yen.errWith other.origin
                "port conflict on ${toString head.port}/${head.proto} between `${head.owner}` and `${other.owner}`"
                {
                  code = "port-conflict";
                  inherit (head) port proto;
                  owners = [
                    head.owner
                    other.owner
                  ];
                  origins = [
                    head.origin
                    other.origin
                  ];
                  fix = "assign distinct ports, protocols, or non-overlapping bind addresses";
                }
              )
            ]
          else
            [ ]
        ) tail
        ++ collectPairErrors tail
      )
        (b.head entries)
        (b.tail entries);

  reducePorts =
    elems:
    (
      badElems:
      (
        goodElems:
        (normalized: {
          value = map (x: b.removeAttrs x [ "origin" ]) normalized;
          errors =
            map (
              e:
              yen.errWith e.origin "ports sink expects `{ port; proto?; bind?; owner?; }`" {
                code = "reduce-type";
                inherit (e) from;
                got = b.typeOf e.value;
                fix = "emit `{ port = 8080; }` or `{ port = 8080; proto = \"tcp\"; bind = \"0.0.0.0\"; owner = \"api\"; }`";
              }
            ) badElems
            ++ collectPairErrors normalized;
        })
          (map (e: normPortEntry e e.value) goodElems)
      )
        (b.filter (e: b.isAttrs e.value && b.isInt (e.value.port or null)) elems)
    )
      (b.filter (e: !(b.isAttrs e.value && b.isInt (e.value.port or null))) elems);
in
{
  yen.kinds.user.sinks.unfree = {
    reduce = yen.reduce.flat;
    allowOrphan = true;
    intoParent.unfree = { unfree, ... }: unfree;
  };

  yen.kinds.place.sinks = {
    persistHome = {
      reduce = yen.reduce.list;
      allowOrphan = true;
    };
    cacheHome = {
      reduce = yen.reduce.list;
      allowOrphan = true;
    };
    unfree = {
      reduce = yen.reduce.flat;
      allowOrphan = true;
    };
    insecure = {
      reduce = yen.reduce.flat;
      allowOrphan = true;
    };
    overlays = {
      raw = true;
      reduce = yen.reduce.list;
      allowOrphan = true;
    };
    liveLinks = {
      reduce = yen.reduce.merge;
      allowOrphan = true;
    };
    agentExtensions = {
      reduce = yen.reduce.list;
      allowOrphan = true;
    };
  };

  yen.kinds.machine.sinks = {
    persist = {
      reduce = yen.reduce.list;
      allowOrphan = true;
    };
    cache = {
      reduce = yen.reduce.list;
      allowOrphan = true;
    };
    caches = {
      reduce = yen.reduce.list;
      allowOrphan = true;
    };
    secrets = {
      reduce = yen.reduce.keyed (x: x.name);
      allowOrphan = true;
    };
    firewall = {
      reduce = yen.reduce.list;
      allowOrphan = true;
    };
    ports = {
      reduce = reducePorts;
      allowOrphan = true;
    };
    services = {
      reduce = yen.reduce.keyed (x: x.name);
      allowOrphan = true;
    };
    homebrew = {
      reduce = yen.reduce.merge;
      allowOrphan = true;
    };
  };

  yen.kinds.root.sinks.fleetServices = {
    reduce = yen.reduce.keyed (x: "${x.host}:${x.name}");
    allowOrphan = true;
  };
}
