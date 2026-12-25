# Reference: every `std.lib` target builder, generated from the `#:` lines in `std/modules/targets.nix`.
{
  yen,
  std,
  rootDir,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  splitLines = s: b.filter b.isString (b.split "\n" s);
  defs = d.stdDefs.lib;
  names = b.sort (x: y: defs.${x}.line < defs.${y}.line) (b.attrNames defs);
  fileLines = b.listToAttrs (
    map
      (f: {
        name = f;
        value = splitLines (b.readFile (rootDir + "/${f}"));
      })
      (
        b.attrNames (
          b.listToAttrs (
            map (n: {
              name = defs.${n}.file;
              value = null;
            }) names
          )
        )
      )
  );
  # The `#:` line right above the binding of each builder.
  docOf =
    n:
    (m: if m == null then null else b.head m) (
      b.match "[[:space:]]*#: (.*)" (b.elemAt fileLines.${defs.${n}.file} (defs.${n}.line - 2))
    );
  # `std.lib.<n>` spans in a doc line become source links.
  linkLib =
    s:
    b.replaceStrings (map (n: "`std.lib.${n}`") (b.attrNames defs)) (map (n: d.std.lib.${n}) (
      b.attrNames defs
    )) s;
  # Formal arguments of the builder; `?` marks one with a default.
  argsOf =
    n:
    (
      fa:
      if fa == { } then
        "see description"
      else
        b.concatStringsSep ", " (map (a: "`${a}${if fa.${a} then "?" else ""}`") (b.attrNames fa))
    )
      (if b.isFunction std.lib.${n} then b.functionArgs std.lib.${n} else { });
  cell = s: b.replaceStrings [ "|" ] [ "\\|" ] s;
in
{
  yen.page.std-lib-reference = {
    title = "Std Library Reference";
    section = yen.section.reference;
    target = "docs/std-lib-reference.md";
    order = 34;
    summary = "Every `std.lib` target builder with its arguments and purpose, read from `std/modules/targets.nix`.";
    checks = {
      every-builder-has-a-doc-line = b.all (n: docOf n != null) names;
    };
    body = ''
      `std.lib` holds the target builders: they turn sinks into real flake outputs and NixOS modules.
      For standard NixOS, Darwin, and Home Manager fleets, ${d.std.modules.nixos} wires `nixosConfigurations`, `homeConfigurations`, `darwinConfigurations`, `hmIntoHost`, `firewall`, `persist`, `caches`, `unfree`, `insecure`, and `overlays` automatically with zero boilerplate.
      Use the builders below when you want explicit control over custom sinks or non-NixOS targets.
      Each builder takes SinkRefs (`from = yen.kinds.host.sinks.nixos`), never sink names as strings.
      The arguments come from the function itself. An argument with `?` has a default.
      The description is the `#:` line above the definition, and each name links to that line.
      For worked examples, see [Machines & Targets](/std/machines-and-targets/) and [Resource Protocol](/std/resources-protocol/).

      ${d.table [ "Builder" "Arguments" "Description" ] (
        map (n: [
          d.std.lib.${n}
          (argsOf n)
          (cell (linkLib (docOf n)))
        ]) names
      )}
    '';
  };
}
