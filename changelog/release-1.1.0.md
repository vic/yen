# Yen 1.1.0 Release Notes & Migration Guide (`1.0.0` → `1.1.0`)

Yen 1.1.0 keeps the 1.0.0 engine model and module surface. It adds typed records, nested settings, new standard-library kinds, and two new kits. It also rewrites every `std` kit as generic wiring: a kit no longer opens firewall ports, hardens services, or adds sub-kits unless you ask for it.

Most fleets migrate in one place: the `settings` you pass to `std` kits. The core API changes only by addition.

---

## Highlights in 1.1.0

### Core engine

- **`types.record`:** a structured value with typed fields. A record checks each field, rejects unknown fields (`unknown-field`), requires every field without a default (`missing-field`), and redacts secret fields like any other type.

- **Nested settings groups:** aspect and kit role `settings` can nest plain attribute sets. Each leaf keeps its own type and default, and an error names the full path (`settings.tls.port`).

- **`tree.select { active = true; }`:** a Cycle component can ask which aspects are active on its own scope.

- **Home and WSL targets:** a target `module` now also collects the `hm`, `wsl`, and `droid` sinks, not only `nixos`, `darwin`, and `home`.

- **Fix:** when several children send modules up with `intoParent` into one `reduce.modules` sink, each child keeps its own module key. In 1.0.0 the children shared the parent key, so NixOS module evaluation kept only the first child (for example, only one of two users).

### Standard library (`std`)

- **New kinds:** `linux` (the shared base of `host` and `guest`), `android`, and `channel`. A `channel` holds the `nixpkgs`, `homeManager`, and `darwin` inputs that a machine builds with. Every `place` has an optional `channel` field.

- **`home.on` takes any `machine`**, not only a `host`, so a standalone home can sit under a `mac` or an `android` device.

- **New sinks:** `caches` on machines (`{ url; publicKey; }`, collected by the new `std.lib.cachesModule`), and `unfree` on `user`, which flows up to the machine.

- **`std.lib.nixpkgsModule`** also collects permitted insecure packages (`insecureFrom`). With `respectGlobalPkgs = true`, it does nothing inside Home Manager when the host sets `home-manager.useGlobalPkgs`.

- **`persist`** accepts plain path strings next to `{ directories; files; }`.

- **New kits:** `host-files` imports per-host files such as `hardware-configuration.nix`. `dotfiles` links the files of a user `dots` sink, from the store or as live symlinks to a checkout.

### Templates

- **New `fleet` template** (`nix flake init -t github:vic/yen#fleet`): a multi-file NixOS and Home Manager fleet with user pools and separate access rules.
- **`kits-homelab`** is split into `hosts.nix`, `services.nix`, `rules.nix`, and `outputs.nix`.
- **`noflake`** fetches Yen from GitHub by default. Pass `--arg yen` and `--arg std` to pin a local or `npins` source.

---

## Moving from `1.0.0` to `1.1.0`

### 1. Kits no longer open firewall ports

Every server role that opened a port now has `openFirewall`, which defaults to `false`. Set it where you depended on the open port:

```nix
# 1.0.0: the port was always open
yen.assemblies.db = yen.kits.postgres { server.at = yen.host.nas; };

# 1.1.0
yen.assemblies.db = yen.kits.postgres {
  server = {
    at = yen.host.nas;
    settings.openFirewall = true;
  };
};
```

This applies to `sshd.server`, `postgres.server`, `monitoring.server`, `monitoring.agent`, and `wireguard.peer`.

### 2. Kit services use `lib.mkDefault`

Kits set `enable`, ports, and similar options with `lib.mkDefault`, so a plain value in your own `nixos` module now wins without `lib.mkForce`. Remove `mkForce` overrides that only existed to beat a kit.

### 3. `sshd`: no hardening, optional port

| `1.0.0` setting | `1.1.0` |
| --- | --- |
| `port = 22` (default) | `port` is optional. Without it, OpenSSH keeps its own default and the kit exports `22`. |
| `passwordAuth = false` | Removed. Set `settings.settings.PasswordAuthentication = false;`. |
| `permitRootLogin = false` | Removed. Set `settings.settings.PermitRootLogin = "no";`. |
| — | `settings` (attrs) is merged into `services.openssh.settings`. |
| — | `openFirewall` (default `false`). |

1.0.0 forced `PasswordAuthentication = false` and `PermitRootLogin = "no"`. 1.1.0 sets neither, so you must state them yourself if you relied on them.

### 4. `borg`: no implicit `sshd`, no default paths

- `borg` no longer imports the `sshd` kit. Add an `sshd` assembly (or use `homelab`) if the backup server needs SSH.
- `client.paths` defaults to `[ ]`, not `[ "/var/lib" ]`. List the paths to back up.
- `client.startAt` and `client.compression` default to `null`, which keeps the Borg module defaults (1.0.0 set `"daily"` and `"auto,zstd"`).
- New: `client.encryption` (attrs), `server.authorizedKeys`, and `server.persist` (default `true`).
- The server fails with an error when its machine has no `addr`.

### 5. `postgres`: databases are a list, exports are parts

| `1.0.0` | `1.1.0` |
| --- | --- |
| `server.settings.database = "app"` | `server.settings.databases = [ "app" ]` (default `[ ]`, no database is created) |
| export `url` | exports `host`, `port`, and `databases` |
| `client.settings.envVar = "DATABASE_URL"` (default) | `envVar` defaults to `null`: no environment variable is set unless you name one |

New server settings: `dataDir`, `openFirewall`, and `persist`. A reader of `peers.server.one.exports.url` must now build the URL from `host`, `port`, and `databases`.

### 6. `wireguard`: explicit peers

1.0.0 derived tunnel addresses from `subnetPrefix` and made placeholder keys. 1.1.0 needs a real entry per peer in a typed record:

```nix
# 1.0.0
yen.assemblies.mesh = yen.kits.wireguard {
  peer.at = [ yen.host.a yen.host.b ];
};

# 1.1.0
yen.assemblies.mesh = yen.kits.wireguard {
  peer = {
    at = [ yen.host.a yen.host.b ];
    settings.peers = {
      a = { tunnelIp = "10.99.0.1/32"; publicKey = "…"; listenPort = 51820; };
      b = { tunnelIp = "10.99.0.2/32"; publicKey = "…"; };
    };
  };
};
```

- Removed settings: `listenPort`, `subnetPrefix`, `publicKey`. Each moves into the peer record, where `listenPort` and `privateKeyFile` are optional.
- Exports are `name`, `tunnelIp`, `publicKey`, and `endpoint`. `endpoint` is `addr:listenPort`, or `null` for a peer behind NAT.
- A peer missing from `settings.peers` fails the fleet.

### 7. `monitoring`, `remote-builders`, `disko`, `facter`

- `monitoring.server`: new `stateDir` and `persist`. The agent export `target` is unchanged.
- `remote-builders`: the client now emits to `os`, so `nix-darwin` machines can use builders too. New: `builder.authorizedKeys`, `builder.supportedFeatures`, `client.protocol` (default `"ssh-ng"`), and `client.sshKey`.
- `disko`: the kit no longer chooses a disk layout. `device` and `fsType` are removed. Point it at your own layout with `dir` (one `<host>.nix` per machine), `file`, or `diskoModule`. With `strict = true`, a missing file fails the fleet.
- `facter`: new `strict` setting. With `strict = true`, a machine without a report fails the fleet; by default it is skipped, as in 1.0.0.

### 8. `homelab` no longer includes `wireguard`

The `homelab` bundle composes `sshd`, `borg`, and `monitoring`. Add a separate `wireguard` assembly with explicit peers (see step 6) if you used its mesh.

### 9. Optional adoptions

- Replace hand-written `attrsOf attrs` settings with `types.record` to get field checks.
- Group related settings into nested sets instead of flat names.
- Replace a hand-written hardware `imports` with the `host-files` kit.
