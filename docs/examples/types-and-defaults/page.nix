# Model: Fleet-wide type validation, derived defaults, and secret redaction.
{
  yen,
  yenPkg,
  std,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  res = yenPkg.eval {
    args = {
      inherit std;
    };
    modules = [
      ./_files/fleet.nix
      d.stdOut
    ];
  };
  bad = yenPkg.eval {
    args = {
      inherit std;
    };
    modules = [
      ./_files/fleet.nix
      ./_files/_bad.nix
    ];
  };
  edgeHost = res.inventory.host.edge;
  hasCode = code: b.any (e: e.code == code) bad.errors;
in
{
  yen.page.types-and-defaults = {
    title = "Validation, Defaults & Redacted Secrets";
    section = yen.section.model;
    target = "docs/types-and-defaults.md";
    order = 20;
    summary = "Catch typos and invalid ports across the whole fleet in one pass, derive defaults, and redact secrets automatically.";
    checks = {
      eval-ok = res.ok;
      derived-fqdn-used-in-caddy = res.out.nixos.edge.services.caddy.virtualHosts ? "edge.example.com";
      record-with-defaults-filled-tls =
        res.out.nixos.edge.services.caddy.enable
        &&
          b.match ".*hsts=true.*"
            res.out.nixos.edge.services.caddy.virtualHosts."edge.example.com".extraConfig != null;
      settings-combine-appended-headers =
        b.match ".*X-Base: 1.*"
          res.out.nixos.edge.services.caddy.virtualHosts."edge.example.com".extraConfig != null
        &&
          b.match ".*X-Edge: 1.*"
            res.out.nixos.edge.services.caddy.virtualHosts."edge.example.com".extraConfig != null;
      port-defaulted-to-443 = res.out.nixos.edge.networking.firewall.allowedTCPPorts == [ 443 ];
      secret-is-redacted-in-inventory =
        b.match "sha256:[0-9a-f]{64}" edgeHost.cloudflareToken != null
        && edgeHost.cloudflareToken != "cf-live-api-token";
      bad-port-caught = !bad.ok && hasCode "type-mismatch";
      unknown-field-caught-with-suggestion =
        hasCode "unknown-field" && b.any (e: b.elem "addr" (e.near or [ ])) bad.errors;
    };
    body = ''
      Yen validates every host in your fleet in one pass, collects all type errors and spelling suggestions together, and hashes `yen.types.secret` values before exporting inventory JSON.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      Here `httpsPort` defaults to `443` and checks that any override stays in `1..65535`.
      `fqdn` derives `"edge.example.com"` automatically from `host.name`.
      `cloudflareToken` is wrapped in `yen.types.secret`, so `nix eval --json .#yen.inventory` replaces it with its SHA-256 digest.

      ${d.output "nix eval .#nixos.edge + .#yen.inventory.host.edge.cloudflareToken" {
        nixos = res.out.nixos.edge;
        redactedToken = edgeHost.cloudflareToken;
      }}

      ## Catching multiple mistakes in one pass

      Suppose a second file adds `broken` with an out-of-range port and a typo (`adrr` instead of `addr`):

      ${d.file ./_files/_bad.nix "modules/_bad.nix"}

      Instead of aborting on the first problem, `nix eval --json .#yen.errors` returns both errors together along with the spelling suggestion `addr`:

      ${d.output "nix eval --json .#yen.errors" (
        map (e: {
          inherit (e) code error;
          near = e.near or [ ];
        }) bad.errors
      )}

      ## Built-in types at a glance

      ${d.table
        [ "Type" "Purpose" ]
        [
          [
            "`yen.types.str`, `int`, `number`, `bool`, `port`, `path`, `attrs`, `any`"
            "Primitives (`port` enforces `1..65535`)"
          ]
          [
            "`yen.types.opt T default` / `yen.types.maybe T`"
            "Optional field with a fallback value, or nullable defaulting to `null`"
          ]
          [
            "`yen.types.derive T (inst: ...)`"
            "Default computed from other fields on the same instance"
          ]
          [
            "`yen.types.listOf T` / `yen.types.attrsOf T`"
            "Typed lists and attribute sets"
          ]
          [
            "`yen.types.record { field = T; }`"
            "Typed records: validates fields and redacts `secret` fields (also inside `listOf` / `attrsOf`). Preserves only written fields unless expanded"
          ]
          [
            "`yen.types.recordWithDefaults schema val`"
            "Recursively fills `opt` and `maybe` defaults inside `record`, `listOf`, and `attrsOf` schemas (and `schema.defaults` does the same for fields)"
          ]
          [
            "`yen.types.combine reducer T`"
            "Combines overrides instead of replacing them (for example `yen.reduce.flat` across `aspect.set` and `host.set`)"
          ]
          [
            "`yen.types.secret T`"
            "Marks a field sensitive so exported inventory replaces it with `sha256:...`"
          ]
          [
            "`yen.types.is pred \"label\"`"
            "Custom predicate check with a clear error description"
          ]
          [
            "`yen.types.rawFunction`"
            "Passes a function through untouched (for Nixpkgs overlays or custom callbacks)"
          ]
          [
            "`yen.kinds.<k>` / `yen.types.selector`"
            "Checked references to another declared instance or an `at` selector"
          ]
        ]
      }

      Next, attach users and disks cleanly without copying host lists in [Organizing Hosts, Users & Sub-Resources](/model/scopes-and-spawns/).
    '';
  };
}
