# Model: a typed service catalog that uses every `yen.types` constructor, plus runbooks typed by ref.
{
  yen,
  yenPkg,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  t = yenPkg.types;
  res = yenPkg.eval ./_files/catalog.nix;
  bad = yenPkg.eval [
    ./_files/catalog.nix
    ./_files/_bad.nix
  ];
  checkout = res.out.manifest.checkout;
  # Rows exported by the old CMDB, checked against a type before any of them reaches the fleet.
  cmdbRow = t.record {
    name = t.str;
    cpu = t.number;
    version = t.is (
      v: b.isString v && b.match "[0-9]+\\.[0-9]+\\.[0-9]+" v != null
    ) "a semver string like 1.4.2";
  };
  cmdbErrors = t.checkWith { } "cmdb" [ ] (t.listOf cmdbRow) (
    b.fromJSON (b.readFile ./_files/cmdb.json)
  );
  runbookJson = t.jsonSafe res.inventory.runbook.checkout-down;
  errorRows = r: map (e: "${e.from} ${b.concatStringsSep "." e.path}: ${e.error}") r.errors;
in
{
  yen.page.typed-service-catalog = {
    title = "A Typed Service Catalog";
    section = yen.section.model;
    target = "docs/typed-service-catalog.md";
    order = 25;
    summary = "Type every field of a service catalog, from semver strings to config paths and start commands, and point runbooks at model elements by ref.";
    checks = {
      eval-ok = res.ok;
      manifest-built-from-typed-fields =
        checkout == {
          version = "2.3.0";
          cpu = 0.5;
          env.CURRENCY = "EUR";
          command = "checkout --config /etc/checkout.toml";
          probe = "/healthz every 10s";
          config = "checkout.toml";
          hasOverlay = true;
          members.ana = [
            "developer"
            "on-call"
          ];
        };
      record-fills-optional-defaults =
        res.inventory.service.checkout.healthcheck == {
          intervalSeconds = 10;
          path = "/healthz";
        };
      bad-entry-gives-one-error-per-field =
        errorRows bad == [
          "runbook:refunds-down forKind: expected a kind reference"
          "service:refunds cpu: expected an int or float"
          "service:refunds healthcheck.path: missing required field `path` in record"
          "service:refunds version: expected a semver string like 1.4.2"
        ];
      cmdb-rows-checked-before-import =
        map (e: e.path) cmdbErrors == [
          [
            "1"
            "cpu"
          ]
          [
            "1"
            "version"
          ]
        ];
      runbook-exports-as-ref-keys =
        runbookJson == {
          forKind = "kind:service";
          ownerField = "field:service:team";
          reportsTo = "sink:service:manifest";
          remedy = "aspect:manifest";
          rollout = "kit:canary";
          keep = "krole:canary:stable";
        };
    };
    body = ''
      A platform team keeps one entry per service.
      Each field has a type, so a wrong value fails at `nix eval` with the service, the field, and what was expected.

      ${d.file ./_files/catalog.nix "modules/catalog.nix"}

      One aspect turns each entry into a deploy manifest.
      The function in `startCommand` is called with the service name, the `healthcheck` record supplies the probe, and `ana` is a `developer` everywhere and also `on-call` on every service:

      ${d.output "nix eval .#manifest.checkout" checkout}

      ## What each type is for

      ${d.table
        [ "Field" "Type" "Why" ]
        [
          [
            "`version`"
            "`yen.types.is pred \"label\"`"
            "Any rule you can write as a function; the label is the error text"
          ]
          [
            "`cpu`"
            "`yen.types.number`"
            "`0.5` and `2` are both valid"
          ]
          [
            "`configFile`"
            "`yen.types.path`"
            "A file in the repository, never a string that may not exist"
          ]
          [
            "`labels`, `env`"
            "`yen.types.attrs`, `yen.types.attrsOf yen.types.str`"
            "Free-form labels, and environment variables whose values must be strings"
          ]
          [
            "`healthcheck`"
            "`yen.types.record { ... }`"
            "Checks each field and fills `opt`/`maybe` defaults (`intervalSeconds = 10`) automatically"
          ]
          [
            "`startCommand`"
            "`yen.types.functionTo yen.types.str`"
            "A function the aspect calls; the error names what it must return"
          ]
          [
            "`overlay`"
            "`yen.types.rawFunction`"
            "A Nixpkgs overlay kept out of the fleet facts, used as-is"
          ]
          [
            "`vendorData`"
            "`yen.types.any`"
            "Data owned by another tool; Yen does not look inside"
          ]
          [
            "`roles` of `member`"
            "`yen.types.combine yen.reduce.flat T`"
            "When a parent spawns `ana` with its own `roles`, they add to hers instead of replacing them"
          ]
        ]
      }

      The record value keeps written fields and fills omitted `opt`/`maybe` defaults:

      ${d.output "nix eval .#yen.inventory.service.checkout.healthcheck" res.inventory.service.checkout.healthcheck}

      ## Runbooks that cannot point at nothing

      `yen.types.kind`, `field`, `sink`, `aspect`, `kit`, and `role` accept only refs of that sort.
      A runbook typed this way breaks at eval when someone renames the service kind, the sink, or the kit role it names.
      `yen.types.jsonSafe` turns the refs (and any functions) into stable keys for export:

      ${d.output "yen.types.jsonSafe yen.inventory.runbook.checkout-down" runbookJson}

      ## One error per bad field

      A rushed entry with a short version, `cpu = "half"`, no health path, and a team where a kind belongs:

      ${d.file ./_files/_bad.nix "modules/refunds.nix"}

      ${d.output "nix eval --json .#yen.errors (from, field, error)" (errorRows bad)}

      ## Check outside data with the same types

      `yen.types.checkWith` runs a type against any value and returns error records, so rows from another system are checked before they become instances:

      ${d.fileLang "json" ./_files/cmdb.json "cmdb.json"}

      ${d.output "yen.types.checkWith { } \"cmdb\" [ ] (listOf cmdbRow) rows" (
        map (e: {
          inherit (e) path error;
        }) cmdbErrors
      )}

      Next, see how defaults and secrets work for fleet fields in [Validation, Defaults & Redacted Secrets](/model/types-and-defaults/).
    '';
  };
}
