# Yen 2.0.0 Release Notes & Migration Guide (`1.2.0` → `2.0.0`)

Yen 2.0.0 unifies reactive Cycle.js boundaries, retires `_member` pseudo-scopes, makes kits self-contained and typed end to end, and delivers zero-boilerplate NixOS, Home Manager, and nix-darwin evaluation via `std.modules.nixos`.

- **First-class boundaries via `kind.intercept`.** `kind.wall` and `kind.passUp` are replaced by composable `yen.cycle.wall` / `yen.cycle.block` middlewares using `SinkRef` identity.
- **Zero `_member` pseudo-scopes.** Role membership (`yen.facts.has kit.roles.role H`) now holds directly on the matched scope `H`.
- **Self-contained, typed kits.** Single-role shorthand, kit-local `aspects` / `invariants` / `private`, typed `slots` + `.bind`, and topological `provides.fields` turn kits into complete reusable units.
- **Zero-boilerplate `std.modules.nixos`.** One import bridges resources, auto-imports `home-manager` once per Linux host with embedded users, and emits `nixosConfigurations`, `homeConfigurations`, and `darwinConfigurations` using per-host `channel` or top-level inputs.

---

## Highlights in 2.0.0

- **Unified Cycle.js boundaries & symmetric combinators:** `yen.cycle.block`, `yen.cycle.wall`, `yen.cycle.isolateSink`, `yen.cycle.filterSink`, and `yen.cycle.redirect` all match sinks by `SinkRef` identity (`yen.same`), unwrap `yen.emit` before `mw.after`, and pass `{ sources, ... }` symmetrically.
- **Direct `tree.*` queries in `cycle`:** `tree.select`, `tree.children`, and `tree.instances` work directly inside `cycle = { tree, ... }:` without `tree = [ ... ]` echo (removed in `2.0.0`, along with `graph.reads`).
- **Full first-class nested aspects:** Organize features under namespaces (`yen.aspects.net.firewall = { at = ...; firewall.tcp = [ 80 ]; };`, immune to sink/meta names like `firewall` or `set`) or attach child aspects directly via `aspects.<name>` (`yen.aspects.user = { at = ...; aspects.gui = { ... }; };`) — both parent and child refs are full `AspectRef`s and merge across files.
- **Canonical `result.inventory`:** Redundant `result.data` alias is removed in `2.0.0`; `result.inventory` is the canonical redacted fleet inventory.
- **Direct role membership & controls:** `yen.facts.has kit.roles.<role> H` holds directly on scope `H`. Roles also gain `use`, `drop`, `set`, and inline `invariant`.
- **Self-contained kits:** Single-role shorthand (`yen.kits.foo = { settings; emit; ... }`), `kit.aspects`, `kit.invariants`, `kit.private` (isolated kinds/sinks/aspects/relations/invariants), typed `slots` + `kit.bind { ... }`, and Stage 2 pure `provides.fields` (`yen.graphs.topo` + `data-provider-cycle`).
- **Selector `spawns` & contextual `into` / `intoParent`:** `yen.kinds.root.spawns.home = yen.kinds.home.where { on = yen.at.isNull; }` filters spawns declaratively; `into` / `intoParent` accept `{ at; emit; wrap?; }` with `parent` in `sources`; `InstRef` is a pure reference while `ScopeView` exposes lazy scope views.
- **Inline `aspect.invariant` & fail-closed typo checks:** Any aspect (or kit role) can declare an inline `invariant` with a custom violation `message`. Typos under `yen.aspects.*` fail closed via `isAspectLeaf` (`unknown-sink` with `near` suggestions) instead of silently creating empty namespaces.
- **Schema, reducer & arg-filling upgrades:**
  - `yen.types.record` fills nested `opt` and `maybe` defaults automatically across instances, kits, settings, and queries, backed by `yen.types.recordWithDefaults`.
  - `yen.reduce.deepMerge`, `yen.reduce.evalWith`, and deterministic module `key` deduplication in `yen.reduce.modules`.
  - Collision-free `fillElement` preserves unknown args (like `lib`, `config`, `pkgs`) and supports `__functor` callables without shadowing sink names such as `pkgs`.
  - `settings` defaults apply at rank `150` with recursive merge and `yen.types.combine` support.
  - `yen.queries.<q>.params` coerces inputs and applies `recordWithDefaults` automatically.
- **Zero-boilerplate `std.modules.nixos` & `yen.helpers.pkgsFor`:** `std.modules.nixos` accepts `{ inputs ? { }, nixpkgs ? ..., home-manager ? ..., nix-darwin ? ..., ... }`, imports `home-manager.nixosModules.home-manager` once per host with embedded users (`std-nixos-hm-base`), bridges non-empty `firewall`/`persist`/`caches`/`unfree`/`insecure`/`overlays`, and emits `nixosConfigurations`, `homeConfigurations`, and `darwinConfigurations` when inputs or `channel` are present.

---

## Moving from `1.2.0` to `2.0.0`

### 1. Replace `kind.wall` / `kind.passUp` with `kind.intercept` (`yen.cycle.wall` / `yen.cycle.block`)

Kind boundaries are now explicit Cycle.js boundary middlewares in `kind.intercept`:

```nix
# 1.2.0
yen.kinds.home = {
  extends = yen.kinds.place;
  wall = true;
  passUp = [ yen.kinds.place.sinks.unfree ];
};

# 2.0.0 (whitelist with `wall`, or blacklist specific OS sinks with `block`)
yen.kinds.home = {
  extends = yen.kinds.place;
  intercept = [
    (yen.cycle.block [
      yen.kinds.machine.sinks.os
      yen.kinds.machine.sinks.nixos
      yen.kinds.machine.sinks.darwin
      yen.kinds.machine.sinks.wsl
      yen.kinds.machine.sinks.droid
    ])
  ];
};
```

All `yen.cycle` sink combinators now match by `SinkRef` identity (`yen.same`), unwrap `yen.emit` before `mw.after` runs, and share symmetric `(sources -> value -> ...)` signatures on `isolateSink` and `filterSink`:

```nix
# 1.2.0 -> 2.0.0
# `isolateSink` and `filterSink` both take `(sources -> value -> ...)`
yen.cycle.isolateSink yen.kinds.host.sinks.ports (sources: p: p + 1)
yen.cycle.filterSink yen.kinds.host.sinks.ports (sources: p: p != 23)
```

### 2. Query `tree.*` directly in `cycle` without `tree = [ ... ]` echo (and use `result.inventory`)

`cycle` components call `tree.select`, `tree.children`, and `tree.instances` directly. Legacy `tree = [ ... ]` output echoes and `graph.reads` are removed in `2.0.0` (returning `tree = [ ... ]` fails closed with `unknown-sink` and migration guidance), and `result.data` is retired in favor of `result.inventory`:

```nix
# 1.2.0
cycle = { tree, ... }: {
  tree = [ { instances = yen.kinds.host; } ];
  out.hosts = map (h: h.name) (tree.select { instances = yen.kinds.host; });
};

# 2.0.0
cycle = { tree, ... }: {
  out.hosts = map (h: h.name) (tree.instances yen.kinds.host);
};
```

### 2b. First-class nested aspects (`yen.aspects.net.firewall` & `aspects.<child>`)

Nest aspects either as namespace groups (immune to sink or meta key collisions like `firewall` or `set`) or as child `aspects.<name>` on an active aspect:

```nix
# Namespace style (even when `firewall` is also a sink name!)
yen.aspects.net.firewall = {
  at = yen.kinds.host;
  firewall.tcp = [ 80 ];
};

# Active parent + child `aspects.<name>` (cross-file merges with `yen.aspects.user.gui`)
yen.aspects.user = {
  at = yen.kinds.user;
  hm.programs.git.enable = true;
  aspects.gui = {
    at = yen.kinds.user;
    hm.programs.alacritty.enable = true;
  };
};
```

### 3. Drop `_member` pseudo-scopes; check `yen.facts.has` directly on `H`

In `1.2.0`, assigning a kit role created a synthetic `_member` child scope under the matched host. In `2.0.0`, `_member` is retired: `yen.facts.has kit.roles.<role> H` holds directly on the matched scope `H`.

```nix
# 1.2.0
yen.invariants.every-host-has-sshd = { H }: {
  bad = H;
  pos = [ (yen.facts.kind yen.kinds.host H) ];
  neg = [
    # previously required matching a child member scope `M`
    (yen.facts.parent M H)
    (yen.facts.has yen.kits.sshd.roles.server M)
  ];
};

# 2.0.0
yen.invariants.every-host-has-sshd = { H }: {
  bad = H;
  pos = [ (yen.facts.kind yen.kinds.host H) ];
  neg = [ (yen.facts.has yen.kits.sshd.roles.server H) ];
};
```

Kit roles also support `use`, `drop`, `set`, and inline `invariant` directly inside `roles.<role>`:

```nix
yen.kits.svc.roles.node = {
  use = [ yen.aspects.base ];
  set = [ (yen.aspects.base { label = "node"; }) ];
  drop = [ yen.aspects.legacy ];
  invariant = { H }: {
    bad = H;
    message = "svc node must not disable healthcheck";
    pos = [
      (yen.facts.has yen.kits.svc.roles.node H)
      (yen.facts.host.okTag H false)
    ];
  };
};
```

### 4. Use self-contained kits (`roles.default`, `slots`/`.bind`, `aspects`, `invariants`, `private`, `provides.fields`)

Single-role kits no longer require an explicit `roles = { ... }` wrapper:

```nix
# 2.0.0 single-role shorthand + typed `slots` + `.bind`
yen.kits.banner = {
  slots = {
    target = yen.types.sink;
    tag = yen.types.opt yen.types.str "prod";
  };
  aspects.helper = { ... };
  invariants.non-empty-addr = { H }: { ... };
  private.sinks.host.bus = { reduce = yen.reduce.list; allowOrphan = true; };
  settings.motd = yen.types.opt yen.types.str "Welcome";
  emit = { slots, settings, ... }: [
    (yen.emit slots.target "${slots.tag}: ${settings.motd}")
  ];
};

yen.assemblies.motd = yen.kits.banner.bind {
  target = yen.kinds.host.sinks.notes;
} {
  at = yen.host.web;
  settings.motd = "Web node";
};
```

Roles can also provide pure Stage 2 field values via `provides.fields`. Dependencies across providers are ordered topologically with `yen.graphs.topo`, and cyclic field dependencies fail closed with `data-provider-cycle`:

```nix
yen.kits.prov.roles.worker.provides.fields = {
  endpoint = {
    reads = [ yen.kinds.host.fields.addr ];
    value = { inst, ... }: "https://${inst.addr}:8443";
  };
};
```

### 5. Selector `spawns`, contextual `into` / `intoParent`, `InstRef`, and `ScopeView`

- **Selector `spawns`:** Filter spawned instances using a `.where` selector (for example, `yen.kinds.root.spawns.home = yen.kinds.home.where { on = yen.at.isNull; };`).
- **Contextual `into` / `intoParent`:** Sink forwards accept `{ at; emit; wrap?; }` and receive `parent` in `sources`:

```nix
yen.kinds.host.sinks.firewall.into.out = {
  at = yen.kinds.host.where { workstation = true; };
  emit = { host, parent, firewall, ... }: {
    workstationFirewall.${host.name} = {
      region = parent.name;
      inherit firewall;
    };
  };
};
```

- **Pure `InstRef` & lazy `ScopeView`:** Instance refs remain clean data references while scope views resolve fields and relationships lazily.

### 6. Inline `aspect.invariant`, custom `message`, and fail-closed `isAspectLeaf`

Declare invariants directly on an aspect and attach human-readable `message` strings to any invariant violation:

```nix
yen.aspects.ssh = {
  at = yen.kinds.host;
  invariant = { H }: {
    bad = H;
    message = "db hosts must never run ssh";
    pos = [
      (yen.facts.has yen.aspects.ssh H)
      (yen.facts.host.role H "db")
    ];
  };
};
```

Misspelled sink keys on an aspect (for example `yen.aspects.web.nixso = ...`) are caught at declaration time via `isAspectLeaf` with `unknown-sink` and `near` suggestions rather than being treated as nested namespace groups.

### 7. Typed defaults, `deepMerge` / `evalWith`, `settings` rank `150`, query `params`, and `std.modules.nixos`

| Area | `1.2.0` | `2.0.0` |
| --- | --- | --- |
| `yen.types.record` | Checked fields; manual defaults | Automatically fills nested `opt` and `maybe` defaults (`yen.types.recordWithDefaults`) |
| `yen.reduce` | `merge`, `modules` | Adds `yen.reduce.deepMerge`, `yen.reduce.evalWith`, and `key` deduplication in `yen.reduce.modules` |
| Arg-filling | Plain functions; sink names could shadow module args | Supports `__functor` callables and preserves unknown args (`lib`, `config`, `pkgs`) cleanly |
| `settings` | Basic aspect settings merge | Ranked at `150` with recursive merge and `yen.types.combine` support |
| Queries | Raw `params` passed unchecked | `yen.queries.<q>.params` coerced and defaulted with `recordWithDefaults` |
| NixOS + HM wiring | Manual `hmIntoHost`, `firewallModule`, `std.lib.nixos`, `hm-module` | `imports = [ inputs.yen-std.modules.nixos ];` wires all of them automatically + `yen.helpers.pkgsFor` |

```nix
# 1.2.0 minimal fleet
{ inputs, yen, ... }:
let std = inputs.yen-std; in
{
  imports = [ std.modules.all ];
  # ... host & user declarations ...
  yen.kinds.user.sinks.hm.intoParent.nixos = std.lib.hmIntoHost { from = yen.kinds.user.sinks.hm; };
  yen.kinds.host.sinks.nixos.into.out = std.lib.nixos {
    from = yen.kinds.host.sinks.nixos;
    builder = inputs.nixpkgs.lib.nixosSystem;
  };
  yen.aspects.hm-module = {
    at = yen.kinds.host.where { users = yen.at.nonEmpty; };
    nixos = inputs.home-manager.nixosModules.home-manager;
  };
}

# 2.0.0 minimal fleet
{ inputs, yen, ... }:
{
  imports = [ inputs.yen-std.modules.nixos ];
  # ... host & user declarations — `std.modules.nixos` handles NixOS, HM, Darwin, and resource sinks!
}
```
