# Kit `agenix`: topology-scoped agenix wiring that derives per-secret recipient public keys from the machines actually consuming each secret.
{ yen, ... }:
let
  b = builtins;
  resolveFile =
    settings: name: s:
    if (s.file or null) != null then
      s.file
    else if settings.secretsDir != null then
      settings.secretsDir + "/${name}.age"
    else
      null;
  uniqSorted =
    xs: b.sort b.lessThan (b.foldl' (acc: x: if b.elem x acc then acc else acc ++ [ x ]) [ ] xs);
in
{
  yen.kits.agenix.roles = {
    host = {
      min = 1;
      settings = {
        hostKeys = yen.types.opt (yen.types.listOf (
          yen.types.record {
            machine = yen.kinds.machine;
            publicKey = yen.types.str;
          }
        )) [ ];
        secretsDir = yen.types.maybe yen.types.path;
        requireKey = yen.types.opt yen.types.bool false;
        strict = yen.types.opt yen.types.bool false;
      };
      exports = {
        publicKey = yen.types.maybe yen.types.str;
        secretNames = yen.types.listOf yen.types.str;
      };
      cycle =
        {
          machine,
          settings,
          secrets,
          ...
        }:
        (
          ownKeys:
          (
            pubKey:
            (
              secretNames:
              (
                resolved:
                (missingFiles: {
                  errors =
                    (
                      if b.length ownKeys > 1 then
                        [
                          "agenix host `${machine.name}` has multiple `settings.hostKeys` entries"
                        ]
                      else
                        [ ]
                    )
                    ++ (
                      if settings.requireKey && secretNames != [ ] && pubKey == null then
                        [
                          "agenix host `${machine.name}` consumes secrets but has no `settings.hostKeys` entry"
                        ]
                      else
                        [ ]
                    )
                    ++ (
                      if settings.strict then
                        map (n: "agenix secret `${n}` file for `${machine.name}` not found") missingFiles
                      else
                        [ ]
                    );
                  exports = {
                    publicKey = pubKey;
                    inherit secretNames;
                  };
                  nixos =
                    (
                      present:
                      if present == { } then
                        { }
                      else
                        {
                          age.secrets = b.mapAttrs (
                            _: entry:
                            {
                              inherit (entry) file;
                            }
                            // (b.intersectAttrs {
                              owner = true;
                              group = true;
                              mode = true;
                              path = true;
                            } entry.raw)
                          ) present;
                        }
                    )
                      (
                        b.listToAttrs (
                          b.concatMap (
                            n:
                            (
                              f:
                              if f != null && b.pathExists f then
                                [
                                  {
                                    name = n;
                                    value = {
                                      file = f;
                                      raw = secrets.${n};
                                    };
                                  }
                                ]
                              else
                                [ ]
                            )
                              resolved.${n}
                          ) secretNames
                        )
                      );
                })
                  (b.filter (n: resolved.${n} == null || !(b.pathExists resolved.${n})) secretNames)
              )
                (b.mapAttrs (n: s: resolveFile settings n s) secrets)
            )
              (b.attrNames secrets)
          )
            (if ownKeys == [ ] then null else (b.head ownKeys).publicKey)
        )
          (b.filter (k: yen.same machine k.machine) settings.hostKeys);
    };
    vault = {
      min = 0;
      max = 1;
      settings = {
        operators = yen.types.opt (yen.types.listOf yen.types.str) [ ];
        suffix = yen.types.opt yen.types.str ".age";
        outKey = yen.types.opt yen.types.str "agenixRecipients";
        pendingOutKey = yen.types.opt yen.types.str "agenixPendingHosts";
      };
      out =
        { settings, peers, ... }:
        (allSecretNames: {
          ${settings.outKey} = b.listToAttrs (
            map (sName: {
              name = "${sName}${settings.suffix}";
              value.publicKeys =
                settings.operators
                ++ b.concatMap (
                  h:
                  if b.elem sName h.exports.secretNames && h.exports.publicKey != null then
                    [ h.exports.publicKey ]
                  else
                    [ ]
                ) peers.host.all;
            }) allSecretNames
          );
          ${settings.pendingOutKey} = b.concatMap (
            h: if h.exports.publicKey == null then [ h.scope.name ] else [ ]
          ) peers.host.all;
        })
          (uniqSorted (b.concatMap (h: h.exports.secretNames) peers.host.all));
    };
  };
}
