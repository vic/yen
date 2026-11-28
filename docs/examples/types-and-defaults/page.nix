# Model: Field types, defaults, derived fields, combine, and recursive `types.secret` redaction.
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
    summary = "Validate fields in one pass, compute defaults with `types.derive`, and redact sensitive values with `types.secret`.";
    checks = {
      eval-ok = res.ok;
      derived-fqdn = res.out.hosts.web.fqdn == "web.example.com";
      secret-redacted =
        b.substring 0 7 res.data.host.web.apiToken == "sha256:"
        && res.data.host.web.apiToken != "super-secret-token";
      bad-caught-port-and-typo = b.elem "type-mismatch" badCodes && b.elem "unknown-field" badCodes;
    };
    body = ''
      Every field on a kind has a Yen type from `types`.
      Yen checks all fields, list items, and attrset values in a single pass and returns structured error records instead of crashing.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      Evaluating the fleet gives derived defaults (`fqdn`, `port`) and redacts `apiToken` across `result.data`, `result.scopes`, and `result.facts`:

      ${d.value {
        out = res.out.hosts.web;
        redactedData = res.data.host.web.apiToken;
      }}

      ## Catching mistakes early

      Adding a host with an out-of-range port (`99999`) and a misspelled field (`adrr`):

      ${d.file ./_files/_bad.nix "variants/bad.nix"}

      Yen reports both problems at once, including close-match suggestions (`near`):

      ${d.value (
        map (e: {
          inherit (e) code error;
        }) bad.errors
      )}

      ## Built-in type constructors

      ${d.table
        [ "Type" "Accepts" ]
        [
          [
            "`str`, `int`, `number`, `bool`, `port`, `path`, `attrs`, `any`"
            "Primitive Nix values (`port` checks `1..65535`)"
          ]
          [
            "`opt T default`"
            "Optional field with a fallback value"
          ]
          [
            "`maybe T`"
            "Nullable field defaulting to `null`"
          ]
          [
            "`derive T (inst: ...)`"
            "Computed default derived from the instance itself"
          ]
          [
            "`combine reducer T`"
            "Custom reducer for per-parent field overrides"
          ]
          [
            "`listOf T`, `attrsOf T`"
            "Deeply validated lists and attribute sets"
          ]
          [
            "`is pred desc`"
            "Custom predicate type with a readable label"
          ]
          [
            "`rawFunction`, `functionTo T`"
            "Functions preserved verbatim without arg-filling"
          ]
          [
            "`secret T`"
            "Marks a field for recursive SHA-256 redaction across queries"
          ]
          [
            "`yen.kinds.<k>`, `kind`, `field`, `sink`, `aspect`, `kit`, `role`, `selector`"
            "Typed Yen references"
          ]
        ]
      }

      Next, see how instances form a scope tree in [Scopes, Spawns & Nested Kinds](/model/scopes-and-spawns/).
    '';
  };
}
