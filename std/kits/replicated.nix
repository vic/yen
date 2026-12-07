# Kit `replicated`: replicated systemd or OCI container workloads with contiguous port claims, opt-in hardening, secret restart triggers, and kernel nftables load balancing.
{ yen, ... }:
let
  b = builtins;
  serviceNameOf =
    settings: assembly: if settings.service != null then settings.service else assembly.name;
  instanceNameOf =
    svcName: replicas: i:
    if replicas == 1 then svcName else "${svcName}-${toString (i + 1)}";
  callWith =
    fn: ctx: (fa: if fa == { } then fn ctx else fn (b.intersectAttrs fa ctx)) (b.functionArgs fn);
  hasPrefix =
    pre: s: b.stringLength s >= b.stringLength pre && b.substring 0 (b.stringLength pre) s == pre;
  lbTable =
    svcName: settings:
    (
      entries:
      (
        rule:
        (ifFilter: {
          family = "ip";
          content = ''
            chain prerouting {
              type nat hook prerouting priority dstnat; policy accept;
              ${ifFilter}${rule}
            }

            chain output {
              type nat hook output priority dstnat; policy accept;
              ${rule}
            }
          '';
        })
          (if settings.balanceInterface != null then "iifname \"${settings.balanceInterface}\" " else "")
      )
        "${settings.protocol} dport ${toString settings.basePort} redirect to :numgen inc mod ${toString settings.replicas} map { ${entries} }"
    )
      (
        b.concatStringsSep ", " (
          b.genList (i: "${toString i} : ${toString (settings.basePort + i)}") settings.replicas
        )
      );
in
{
  yen.kits.replicated.roles.worker = {
    min = 1;
    settings = {
      service = yen.types.maybe yen.types.str;
      basePort = yen.types.port;
      replicas = yen.types.opt yen.types.int 1;
      protocol = yen.types.opt yen.types.str "tcp";
      bind = yen.types.opt yen.types.str "0.0.0.0";
      balance = yen.types.opt yen.types.bool true;
      balanceInterface = yen.types.maybe yen.types.str;
      harden = yen.types.opt yen.types.bool false;
      envFiles = yen.types.opt (yen.types.listOf yen.types.str) [ ];
      secretFiles = yen.types.opt (yen.types.listOf yen.types.path) [ ];
      mkUnit = yen.types.maybe yen.types.rawFunction;
      mkContainer = yen.types.maybe yen.types.rawFunction;
      containerPort = yen.types.maybe yen.types.port;
      containerHostNetwork = yen.types.opt yen.types.bool true;
    };
    exports = {
      service = yen.types.str;
      host = yen.types.str;
      basePort = yen.types.port;
      replicas = yen.types.int;
      ports = yen.types.listOf yen.types.port;
    };
    errors =
      { settings, ... }:
      if settings.replicas < 0 then
        "replicated `replicas` must be >= 0"
      else if settings.mkUnit != null && settings.mkContainer != null then
        "replicated role cannot set both `mkUnit` and `mkContainer`"
      else if settings.replicas > 0 && settings.basePort + settings.replicas - 1 > 65535 then
        "replicated port range ${toString settings.basePort}..${
          toString (settings.basePort + settings.replicas - 1)
        } exceeds 65535"
      else
        [ ];
    emit =
      {
        machine,
        settings,
        assembly,
        ...
      }:
      {
        exports = {
          service = serviceNameOf settings assembly;
          host = if machine.addr != null then machine.addr else machine.name;
          inherit (settings) basePort replicas;
          ports = b.genList (i: settings.basePort + i) (
            if settings.replicas > 0 then settings.replicas else 0
          );
        };
      };
    ports =
      { settings, assembly, ... }:
      (
        svcName:
        yen.many (
          b.genList (i: {
            port = settings.basePort + i;
            proto = settings.protocol;
            inherit (settings) bind;
            owner = svcName;
          }) (if settings.replicas > 0 then settings.replicas else 0)
        )
      )
        (serviceNameOf settings assembly);
    services =
      { settings, assembly, ... }:
      {
        ${serviceNameOf settings assembly} = {
          port = settings.basePort;
          inherit (settings) replicas;
        };
      };
    nixos =
      {
        machine,
        settings,
        assembly,
        lib,
        pkgs ? { },
        config ? { },
        ...
      }:
      (
        svcName:
        (
          count:
          (
            hashes:
            (
              hardeningDefaults:
              (
                unitServices:
                (
                  containers:
                  (
                    containerTriggers:
                    (
                      lbModule:
                      (
                        allServices:
                        (if allServices != { } then { systemd.services = allServices; } else { })
                        // (if containers != { } then { virtualisation.oci-containers.containers = containers; } else { })
                        // lbModule
                      )
                        (unitServices // containerTriggers)
                    )
                      (
                        if settings.balance && count > 1 then
                          {
                            networking.nftables = {
                              enable = lib.mkDefault true;
                              tables."yen_lb_${svcName}" = lbTable svcName settings;
                            };
                          }
                        else
                          { }
                      )
                  )
                    (
                      if settings.mkContainer != null && hashes != [ ] then
                        b.listToAttrs (
                          b.genList (i: {
                            name = "podman-${instanceNameOf svcName count i}";
                            value.restartTriggers = hashes;
                          }) count
                        )
                      else
                        { }
                    )
                )
                  (
                    if settings.mkContainer == null then
                      { }
                    else
                      b.listToAttrs (
                        b.genList (
                          i:
                          (
                            unitName:
                            (
                              port:
                              (
                                userContainer:
                                (
                                  rawOpts:
                                  (
                                    hasNet:
                                    (
                                      effOpts:
                                      (
                                        hostNet:
                                        (portBind: {
                                          name = unitName;
                                          value =
                                            userContainer
                                            // {
                                              extraOptions = effOpts;
                                            }
                                            // (
                                              if !hostNet && settings.containerPort != null then
                                                {
                                                  ports = [ portBind ] ++ (userContainer.ports or [ ]);
                                                }
                                              else
                                                { }
                                            )
                                            // (
                                              if settings.envFiles != [ ] then
                                                {
                                                  environmentFiles = settings.envFiles ++ (userContainer.environmentFiles or [ ]);
                                                }
                                              else
                                                { }
                                            );
                                        })
                                          (
                                            if settings.bind != "0.0.0.0" then
                                              "${settings.bind}:${toString port}:${toString settings.containerPort}"
                                            else
                                              "${toString port}:${toString settings.containerPort}"
                                          )
                                      )
                                        (b.elem "--network=host" effOpts)
                                    )
                                      ((if !hasNet && settings.containerHostNetwork then [ "--network=host" ] else [ ]) ++ rawOpts)
                                  )
                                    (b.any (hasPrefix "--network") rawOpts)
                                )
                                  (userContainer.extraOptions or [ ])
                              )
                                (
                                  callWith settings.mkContainer {
                                    index = i + 1;
                                    name = unitName;
                                    inherit
                                      port
                                      pkgs
                                      config
                                      lib
                                      machine
                                      settings
                                      ;
                                  }
                                )
                            )
                              (settings.basePort + i)
                          )
                            (instanceNameOf svcName count i)
                        ) count
                      )
                  )
              )
                (
                  if settings.mkUnit == null then
                    { }
                  else
                    b.listToAttrs (
                      b.genList (
                        i:
                        (
                          unitName:
                          (
                            port:
                            (userUnit: {
                              name = unitName;
                              value =
                                userUnit
                                // (
                                  if hashes != [ ] then
                                    {
                                      restartTriggers = (userUnit.restartTriggers or [ ]) ++ hashes;
                                    }
                                  else
                                    { }
                                )
                                // {
                                  serviceConfig =
                                    hardeningDefaults
                                    // (userUnit.serviceConfig or { })
                                    // (
                                      if settings.envFiles != [ ] then
                                        {
                                          EnvironmentFile = settings.envFiles ++ (userUnit.serviceConfig.EnvironmentFile or [ ]);
                                        }
                                      else
                                        { }
                                    );
                                };
                            })
                              (
                                callWith settings.mkUnit {
                                  index = i + 1;
                                  name = unitName;
                                  inherit
                                    port
                                    pkgs
                                    config
                                    lib
                                    machine
                                    settings
                                    ;
                                }
                              )
                          )
                            (settings.basePort + i)
                        )
                          (instanceNameOf svcName count i)
                      ) count
                    )
                )
            )
              (
                if settings.harden then
                  {
                    DynamicUser = lib.mkDefault true;
                    ProtectSystem = lib.mkDefault "strict";
                    ProtectHome = lib.mkDefault true;
                    PrivateTmp = lib.mkDefault true;
                    CapabilityBoundingSet = lib.mkDefault "";
                    NoNewPrivileges = lib.mkDefault true;
                  }
                else
                  { }
              )
          )
            (map (f: b.hashFile "sha256" f) (b.filter b.pathExists settings.secretFiles))
        )
          (if settings.replicas > 0 then settings.replicas else 0)
      )
        (serviceNameOf settings assembly);
  };
}
