# Kit `caddy`: generic Caddy TLS reverse proxy with locality-aware backend routing, port claims, and opt-in public firewall.
{ yen, ... }:
let
  b = builtins;
  machineSinks = (yen.kinds.machine or { }).sinks or { };
  sinkSlot =
    name:
    if machineSinks ? ${name} then
      yen.types.opt yen.types.sink machineSinks.${name}
    else
      yen.types.sink;
  ownRoutes = machine: settings: b.filter (r: yen.same machine r.machine) settings.routes;
  renderHandle =
    scheme: localAddr: edgeScope: bp: r:
    (
      targetHost:
      (
        proxyLine:
        if r.pathPrefix == null then
          ''
            handle {
              ${proxyLine}
            }''
        else if r.stripPrefix then
          ''
            handle ${r.pathPrefix}* {
              uri strip_prefix ${r.pathPrefix}
              ${proxyLine}
            }''
        else
          ''
            handle ${r.pathPrefix}* {
              ${proxyLine}
            }''
      )
        "reverse_proxy ${scheme}://${targetHost}:${toString r.port}"
    )
      (if yen.same edgeScope bp.scope then localAddr else r.host);
in
{
  yen.kits.caddy = {
    slots = {
      nixos = sinkSlot "nixos";
      firewall = sinkSlot "firewall";
      ports = sinkSlot "ports";
    };
    roles = {
      edge = {
        min = 1;
        settings = {
          domain = yen.types.str;
          email = yen.types.maybe yen.types.str;
          openFirewall = yen.types.opt yen.types.bool false;
          httpPort = yen.types.opt yen.types.port 80;
          httpsPort = yen.types.opt yen.types.port 443;
          globalConfig = yen.types.maybe yen.types.str;
          scheme = yen.types.opt yen.types.str "http";
          localAddr = yen.types.opt yen.types.str "127.0.0.1";
        };
        exports.domain = yen.types.str;
        emit =
          {
            machine,
            settings,
            assembly,
            peers,
            slots,
            ...
          }:
          (
            allRoutes:
            (
              prefixed:
              (catchAll: {
                exports.domain = settings.domain;
                emit = [
                  (yen.emit slots.ports {
                    port = settings.httpPort;
                    proto = "tcp";
                    bind = "0.0.0.0";
                    owner = "caddy:${assembly.name}";
                  })
                  (yen.emit slots.ports {
                    port = settings.httpsPort;
                    proto = "tcp";
                    bind = "0.0.0.0";
                    owner = "caddy:${assembly.name}";
                  })
                  (yen.emit slots.firewall (
                    if settings.openFirewall then
                      {
                        tcp = [
                          settings.httpPort
                          settings.httpsPort
                        ];
                      }
                    else
                      { }
                  ))
                  (yen.emit slots.nixos (
                    { lib, ... }:
                    {
                      services.caddy = {
                        enable = lib.mkDefault true;
                      }
                      // (if settings.email != null then { inherit (settings) email; } else { })
                      // (if settings.globalConfig != null then { inherit (settings) globalConfig; } else { })
                      // (
                        if allRoutes != [ ] then
                          {
                            virtualHosts.${settings.domain}.extraConfig = b.concatStringsSep "\n\n" (
                              map (x: renderHandle settings.scheme settings.localAddr machine x.bp x.r) (prefixed ++ catchAll)
                            );
                          }
                        else
                          { }
                      );
                    }
                  ))
                ];
              })
                (b.filter (x: x.r.pathPrefix == null) allRoutes)
            )
              (b.filter (x: x.r.pathPrefix != null) allRoutes)
          )
            (b.concatMap (bp: map (r: { inherit bp r; }) bp.exports.routes) peers.backend.all);
      };
      backend = {
        min = 0;
        settings.routes = yen.types.listOf (
          yen.types.record {
            machine = yen.kinds.machine;
            port = yen.types.port;
            host = yen.types.maybe yen.types.str;
            pathPrefix = yen.types.maybe yen.types.str;
            stripPrefix = yen.types.opt yen.types.bool false;
          }
        );
        exports.routes = yen.types.listOf yen.types.attrs;
        errors =
          { machine, settings, ... }:
          (
            mine:
            if mine == [ ] then
              "caddy backend `${machine.name}` needs at least one `settings.routes` entry with `machine` set to it"
            else if b.any (r: r.host == null && machine.addr == null) mine then
              "caddy backend `${machine.name}` requires `addr` or route `host`"
            else
              [ ]
          )
            (ownRoutes machine settings);
        emit =
          { machine, settings, ... }:
          (
            mine:
            if mine == [ ] then
              { }
            else
              {
                exports.routes = map (r: {
                  host =
                    if r.host != null then
                      r.host
                    else if machine.addr != null then
                      machine.addr
                    else
                      machine.name;
                  inherit (r) port pathPrefix stripPrefix;
                }) mine;
              }
          )
            (ownRoutes machine settings);
      };
    };
  };
}
