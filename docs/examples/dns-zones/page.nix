# Model: a reusable DNS library with exact-count sinks, raw hooks, and errors that suggest the fix.
{
  yen,
  yenPkg,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  res = yenPkg.eval ./_files/dns.nix;
  typos = yenPkg.eval [
    ./_files/dns.nix
    ./_files/_typos.nix
  ];
  conflict = yenPkg.eval [
    ./_files/dns.nix
    ./_files/_conflict.nix
  ];
  inherit (res.out) zonefile;
  # The deploy tool reads each hook's arguments, then calls it with its own values.
  hookArgs = b.mapAttrs (_: map b.functionArgs) res.out.hooks;
  hookRuns = b.mapAttrs (
    zone: hs:
    map (
      f:
      f {
        zone = res.inventory.zone.${zone}.origin;
        serial = 2026113001;
      }
    ) hs
  ) res.out.hooks;
  errorRows =
    r:
    map (
      e: { inherit (e) from code error; } // (if e ? near then { inherit (e) near; } else { })
    ) r.errors;
in
{
  yen.page.dns-zones = {
    title = "A Reusable DNS Library";
    section = yen.section.model;
    target = "docs/dns-zones.md";
    order = 35;
    summary = "Ship `zone` and `record` kinds that demand exactly one SOA, allow one mail policy, let an open migration lower the TTL, and reject a mistyped CNAME with the right name.";
    checks = {
      eval-ok = res.ok;
      zone-files-rendered =
        zonefile == {
          example = [
            "$ORIGIN example.com."
            "$TTL 60"
            "@ IN SOA ns1.example.net. hostmaster.example.net. 1 7200 900 1209600 300"
            "@ IN MX 10 mail.example.net."
            "app IN CNAME www"
            "status IN CNAME example.statuspage.io."
            "www IN A 203.0.113.10"
          ];
          internal = [
            "$ORIGIN corp.example."
            "$TTL 3600"
            "@ IN SOA ns1.example.net. hostmaster.example.net. 1 7200 900 1209600 300"
            "wiki IN A 10.0.0.5"
          ];
        };
      hooks-keep-both-arguments =
        hookArgs.example == [
          {
            zone = false;
            serial = false;
          }
        ];
      hooks-get-the-deploy-tool-arguments =
        hookRuns == {
          example = [ "nsupdate example.com. serial 2026113001" ];
          internal = [ "nsupdate corp.example. serial 2026113001" ];
        };
      record-index-uses-ref-keys =
        res.out.recordIndex == {
          "inst:record:app" = "example";
          "inst:record:status" = "example";
          "inst:record:wiki" = "internal";
          "inst:record:www" = "example";
        };
      typos-named-with-suggestion =
        errorRows typos == [
          {
            from = "zone:example/record:api";
            code = "error";
            error = "record `api` is an A record without an `address`";
          }
          {
            from = "zone:example/record:docs";
            code = "unknown-record";
            error = "CNAME target `ww.example.com.` is not a record of this zone";
            near = [ "www" ];
          }
        ];
      second-soa-and-mx-rejected =
        map (e: e.code) conflict.errors == [
          "maybe"
          "one"
        ];
    };
    body = ''
      A DNS team writes the `zone` and `record` kinds once.
      Other teams add records by ref, and the kinds decide what a valid zone is.

      ${d.file ./_files/dns.nix "modules/dns.nix"}

      ${d.output "nix eval .#zonefile" zonefile}

      ## Sinks that count

      ${d.table
        [ "Sink" "Reducer" "Rule" ]
        [
          [
            "`soa`"
            "`yen.reduce.one`"
            "Exactly one element; none or two is an error"
          ]
          [
            "`mx`"
            "`yen.reduce.maybe`"
            "Zero or one element; `internal` has no mail and gets `null`"
          ]
          [
            "`ttl`"
            "`yen.reduce.last`"
            "Keeps the last element. A zone's own aspects come first and its children after them, so the open migration of `example` wins with `60`"
          ]
        ]
      }

      `yen.reduce.last` orders a scope's own aspects by name, so use it where the emitters sit at different depths, as here, and not between two aspects at the same scope.
      When a second team also writes an SOA and a mail policy for `example`, both reducers fail:

      ${d.file ./_files/_conflict.nix "modules/marketing.nix"}

      ${d.output "nix eval --json .#yen.errors" (
        map (e: {
          inherit (e) code error origins;
        }) conflict.errors
      )}

      ## Hooks that keep their own arguments

      Yen fills the arguments it knows of a function it emits: `{ zone, serial }: ...` would become a functor with this zone already applied, which `builtins.functionArgs` rejects and `lib.functionArgs` lists as `serial` only.
      A deploy tool that reads the arguments to decide what to pass would never pass `zone`.
      `yen.lit` emits the function as it is, so the tool sees both arguments and calls the hook with its own values at publish time:

      ${d.output "builtins.functionArgs of each hook, and the hooks called with { zone; serial; }" {
        args = hookArgs;
        runs = hookRuns;
      }}

      ## Errors that say how to fix them

      An aspect can emit `errors`.
      `yen.err` builds a plain error, `yen.errWith` adds a `code`, a `fix`, and `near`, and `yen.near` ranks the known names closest to a typo.
      Yen sets `from` to the scope that emitted the error, and `yen.renderKind scope.kind` prints the kind path in a message:

      ${d.file ./_files/_typos.nix "modules/rushed.nix"}

      ${d.output "nix eval --json .#yen.errors" (errorRows typos)}

      `target` accepts a record by ref or an outside name as text; `yen.isRef` tells them apart.
      `yen.refKey` gives each ref a stable key, used here to index every record for tools outside Nix:

      ${d.output "nix eval .#recordIndex" res.out.recordIndex}

      Next, see how to type every field of an entry in [A Typed Service Catalog](/model/typed-service-catalog/).
    '';
  };
}
