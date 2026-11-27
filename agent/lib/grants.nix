# Ref-based capability grants for agent-proposed fleet changes (zero string tags!).
yen:
let
  b = builtins;

  scopeIdOf =
    ref:
    if b.isAttrs ref && ref ? __scope then
      ref.__scope.id
    else if b.isAttrs ref && ref ? __inst then
      "${yen.renderKind ref.__inst.kind}:${ref.__inst.name}"
    else if b.isAttrs ref && ref ? __kind then
      "kind:${yen.renderKind ref.__kind}"
    else
      toString ref;

  sinkNameOf = ref: if b.isAttrs ref && ref ? __sink then ref.__sink.name else toString ref;

  # Create a capability grant over scope/instance/kind refs and sink refs.
  grant =
    {
      scopes ? [ ],
      sinks ? [ ],
      allowLaws ? false,
    }:
    {
      __yenGrant = true;
      scopes = map scopeIdOf (if b.isList scopes then scopes else [ scopes ]);
      sinks = map sinkNameOf (if b.isList sinks then sinks else [ sinks ]);
      inherit allowLaws;
    };

  # Intersection (narrowing) of two grants — monotonic attenuation!
  narrow = g1: g2: {
    __yenGrant = true;
    scopes = b.filter (x: b.elem x g2.scopes) g1.scopes;
    sinks = b.filter (x: b.elem x g2.sinks) g1.sinks;
    allowLaws = g1.allowLaws && g2.allowLaws;
  };

  edgeScopeMatches =
    allowedScopes: scopeId:
    b.any (
      pat:
      pat == "*"
      || pat == scopeId
      || (
        b.stringLength pat > 5
        && b.substring 0 5 pat == "kind:"
        && b.match ".*(^|/)${b.substring 5 (b.stringLength pat - 5) pat}:.*" scopeId != null
      )
    ) allowedScopes;

  edgeAllowed =
    g: e:
    (g.sinks == [ ] || b.elem e.sink g.sinks)
    && (g.scopes == [ ] || edgeScopeMatches g.scopes e.to || edgeScopeMatches g.scopes e.from);

  checkEdges =
    g: edges:
    (denied: {
      ok = denied == [ ];
      inherit denied;
    })
      (b.filter (e: !(edgeAllowed g e)) edges);
in
{
  inherit
    grant
    narrow
    edgeAllowed
    checkEdges
    ;
}
