# Stage 7: Canonical `result` projection, recursive `jsonSafe` secret redaction,
# `targets.<kind>.<name>.module`, `impact`, `ask`, and fail-closed `out`/`flake`.
self:
let
  b = builtins;
  h = self._core.helpers;
  t = self._core.types;
  g = self._core.graphs;

  # Recursively redact ALL secret fields on a scope AND its `parent`/`up`/`rup`!
  redactScopeChain =
    decl: scObj:
    (
      kd:
      (
        redactedData:
        t.jsonSafe redactedData
        // {
          inherit (scObj) __scope;
          inherit (scObj) _key;
          inherit (scObj) id;
          inherit (scObj) kind;
          inherit (scObj) name;
          inherit (scObj) depth;
          parent = if scObj.parent == null then null else redactScopeChain decl scObj.parent;
          up = map (anc: anc.id) scObj.up;
          rup = map (anc: anc.id) scObj.rup;
          ref =
            if scObj.__instRef ? __inst then
              {
                inherit (scObj.__instRef.__inst) kind name;
              }
            else
              {
                inherit (scObj) kind name;
              };
        }
      )
        (if kd != null then t.redactTree kd.fields scObj.data else scObj.data)
    )
      (decl.kinds.${scObj.kindKey} or null);

  redactedInventory =
    decl: tree:
    b.mapAttrs (
      tk: instMap:
      (kd: b.mapAttrs (_: data: if kd != null then t.redactTree kd.fields data else data) instMap) (
        decl.kinds.${tk} or null
      )
    ) tree.instData;

  modSinkList =
    sinkVals:
    b.concatLists (
      map (sn: if b.isList (sinkVals.${sn} or null) then sinkVals.${sn} else [ ]) [
        "nixos"
        "darwin"
        "hm"
        "home"
        "wsl"
        "droid"
      ]
    );

  # Build `targets.<kind>.<name>.module` for incremental adoption / Clan / VM test reuse!
  buildTargets =
    decl: tree: routed:
    b.mapAttrs (
      kKey: instScopes:
      b.mapAttrs (
        instName: scList:
        (
          scObj:
          (
            kd:
            (sinkVals: {
              inherit (scObj) id;
              scopes = map (s: s.id) scList;
              sinks = sinkVals;
              module = {
                imports = modSinkList sinkVals;
              };
            })
              (h.genAttrs (h.names (kd.sinks or { })) (sn: (routed.memo.${sn}.${scObj.id}.value or null)))
          )
            (decl.kinds.${kKey} or { })
        )
          (b.head scList)
      ) instScopes
    ) tree.byInst;

  # Impact query: downstream scopes reached from `startScope` via sink edges & tree reads!
  computeImpact =
    routed: start:
    (
      startId:
      (depG: {
        from = startId;
        reached = b.filter (x: x != startId) (g.reachFrom depG startId);
      })
        (
          g.fromEdges (
            map (e: {
              inherit (e) from to;
            }) routed.edges
            ++ b.concatMap (
              rd:
              h.optional rd.wholeFleet {
                from = startId;
                to = rd.from;
              }
            ) routed.reads
          )
        )
    )
      (if h.isScope start then start.__scope.id else toString start);

  # Stored `yen.queries.<name>` callable via `result.ask.<name> params`
  buildAsk =
    decl: result:
    b.mapAttrs (
      qName: qDecl:
      if b.isFunction qDecl then
        params: qDecl (params // { inherit result; })
      else if b.isAttrs qDecl && b.isFunction (qDecl.answer or null) then
        params: qDecl.answer (params // { inherit result; })
      else
        _:
        h.errWith "query:${qName}" "query `${qName}` must provide an `answer` function" {
          code = "bad-query";
          fix = "write `yen.queries.${qName}.answer = { result, ... }: ...;`";
        }
    ) decl.queries;

  # Schema summary (JSON-safe)
  buildSchema = decl: {
    kinds = b.mapAttrs (_: kd: {
      inherit (kd)
        path
        supers
        wall
        childKinds
        ;
      fields = b.mapAttrs (_: f: if t.isType f then (t.toType f).name else "group") kd.fields;
      sinks = h.names kd.sinks;
    }) decl.kinds;
    aspects = h.names decl.aspects;
    kits = b.mapAttrs (_: kd: h.names (kd.roles or { })) decl.kits;
    assemblies = b.mapAttrs (_: a: {
      inherit (a) kit;
      roles = h.names a.roles;
    }) decl.assemblies;
  };

  # Label trust map (`yen.labels."agent/" = { trust = 1; }`)
  unlabeled = {
    trust = 0;
    prefix = null;
    file = null;
  };

  labelForOrigins =
    labelTable: origins:
    b.foldl' (acc: x: if acc == null || (x.trust or 0) < (acc.trust or 0) then x else acc) null (
      b.concatMap (
        f:
        map (
          p:
          labelTable.${p}
          // {
            prefix = p;
            file = f;
          }
        ) (b.filter (p: h.hasInfix "/${p}" f || h.hasPrefix p f) (h.names labelTable))
      ) origins
    );

  buildLabels =
    decl:
    if decl.labels == { } then
      { }
    else
      b.mapAttrs (
        _: asp: (lbl: if lbl == null then unlabeled else lbl) (labelForOrigins decl.labels asp.origins)
      ) decl.aspects;

  finalize =
    loaded: decl: tree: act: routed: checked:
    h.fix (
      result:
      (isOk: rawOut: failPayload: {
        ok = isOk;
        inherit (checked) errors warnings check;
        inherit (act)
          undefined
          active
          settings
          explain
          ;
        inherit (routed) reduced;
        out = if isOk then rawOut else failPayload;
        flake = {
          yen = b.removeAttrs result [ "flake" ];
        }
        // (
          if !isOk then
            failPayload
          else if decl.flake != null then
            if b.isFunction decl.flake then decl.flake (routed.rootSources // { out = rawOut; }) else decl.flake
          else
            rawOut
        );
        scopes = map (redactScopeChain decl) (tree.scopes ++ act.members);
        inventory = redactedInventory decl tree;
        data = redactedInventory decl tree;
        schema = buildSchema decl;
        graph = {
          edges = map (e: b.removeAttrs e [ "aspectRef" ]) routed.edges;
          inherit (routed) reads;
        };
        impact = computeImpact routed;
        inherit (decl) declaredIn;
        labels = buildLabels decl;
        targets = buildTargets decl tree routed;
        inherit (decl) queries;
        ask = buildAsk decl result;
        facts = tree.edbFacts ++ act.memberFacts;
        meta = {
          engineHash = self._meta.engineHash;
          inherit (loaded) modulesHash;
          moduleCount = b.length loaded.modules;
        };
      })
        (checked.errors == [ ] && act.undefined == [ ] && checked.check.ok && checked.check.opaque == [ ])
        (routed.memo.out.root.value or { })
        {
          invalid-flake-errors = {
            inherit (checked) errors;
            inherit (act) undefined;
            inherit (checked.check)
              violations
              incomplete
              opaque
              ;
          };
        }
    );
in
{
  inherit finalize;
}
