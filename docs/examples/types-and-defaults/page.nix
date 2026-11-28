# Model: Field types, defaults, derived fields, and recursive `types.secret` redaction on real Caddy config.
{
  yen,
  yenPkg,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  res = yenPkg.eval ./_files;
  bad = yenPkg.eval [
    ./_files/fleet.nix
    ./_files/_bad.nix
  ];
  badCodes = map (e: e.code) bad.errors;
in
{
  yen.page.types-and-defaults = {
    title = "Types, Defaults & Secrets";
    section = yen.section.model;
    target = "docs/types-and-defaults.md";
    order = 20;
    summary = "Validate ports and host fields in one pass, derive FQDNs with `types.derive`, and redact tokens with `types.secret`.";
    checks = {
      eval-ok = res.ok;
      caddy-configured =
        res.out.nixos.edge.services.caddy.enable
        &&
          res.out.nixos.edge.services.caddy.virtualHosts."edge.example.com".serverAliases
          == [ "www.example.com" ]
        && res.out.nixos.edge.networking.firewall.allowedTCPPorts == [ 443 ];
      secret-redacted =
        b.substring 0 7 res.data.host.edge.cloudflareToken == "sha256:"
        && res.data.host.edge.cloudflareToken != "cf-live-api-token";
      bad-caught-port-and-typo = b.elem "type-mismatch" badCodes && b.elem "unknown-field" badCodes;
    };
    body = ''
      Typed fields catch misconfigured ports, bad domains, and typos before NixOS builds anything.
      Fields marked with `types.secret` stay readable inside your modules while redacting automatically to SHA-256 digests when you query `.#yen.data`, `.#yen.scopes`, or `.#yen.facts`.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      Inspect the Caddy config and confirm that `cloudflareToken` is redacted from CLI queries:

      ${d.sh ''
        nix eval .#nixos.edge
        nix eval --json .#yen.data.host.edge.cloudflareToken
      ''}

      ${d.output "nix eval .#nixos.edge + .#yen.data.host.edge.cloudflareToken" {
        nixos = res.out.nixos.edge;
        redactedToken = res.data.host.edge.cloudflareToken;
      }}

      ## Catching mistakes before deployment

      Adding a host with port `99999` and a misspelled `adrr` field:

      ${d.file ./_files/_bad.nix "variants/bad.nix"}

      `nixos-rebuild` refuses to deploy, and `nix eval --json .#yen.errors` returns every problem at once with typo suggestions (`near`):

      ${d.output "nix eval --json .#yen.errors" (
        map (e: {
          inherit (e) code error;
        }) bad.errors
      )}

      ## Built-in type constructors

      ${d.table
        [ "Type" "Purpose" ]
        [
          [
            "`str`, `int`, `number`, `bool`, `port`, `path`, `attrs`, `any`"
            "Primitive values (`port` checks `1..65535`)"
          ]
          [
            "`opt T default`, `maybe T`"
            "Optional field with a default, or nullable defaulting to `null`"
          ]
          [
            "`derive T (inst: ...)`"
            "Computed default derived from the instance (such as `fqdn`)"
          ]
          [
            "`combine reducer T`"
            "Custom strategy for combining per-parent overrides"
          ]
          [
            "`listOf T`, `attrsOf T`"
            "Deeply validated lists and attribute sets"
          ]
          [
            "`is pred desc`"
            "Custom predicate type with a clear error description"
          ]
          [
            "`rawFunction`, `functionTo T`"
            "Functions preserved verbatim (for overlays and callbacks)"
          ]
          [
            "`secret T`"
            "Recursive SHA-256 redaction across JSON queries and Datalog facts"
          ]
          [
            "`yen.kinds.<k>`, `kind`, `field`, `sink`, `aspect`, `kit`, `role`, `selector`"
            "Typed Yen references"
          ]
        ]
      }

      Next, see how users and nested disks mount into hosts in [Scopes, Spawns & Nested Kinds](/model/scopes-and-spawns/).
    '';
  };
}
