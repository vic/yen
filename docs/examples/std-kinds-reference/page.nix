# Reference: every kind and sink that `std` declares, generated from the std files and the evaluated schema.
{
  yen,
  yenPkg,
  std,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  schema =
    (yenPkg.eval {
      modules = [ std.modules.all ] ++ b.attrValues std.kits;
    }).schema.kinds;
  kindDefs = d.stdDefs.kinds;
  sinkDefs = d.stdDefs.sinks;
  kindNames = b.sort (x: y: kindDefs.${x}.line < kindDefs.${y}.line) (b.attrNames kindDefs);
  declared = k: b.attrNames (sinkDefs.${k} or { });
  # The kind that declares sink `s` for kind `k`: `k` itself, else the nearest super.
  ownerOf =
    k: s:
    if b.elem s (declared k) then
      k
    else
      b.foldl' (acc: sup: if acc != null then acc else ownerOf sup s) null (schema.${k}.supers or [ ]);
  kindLink = k: d.std.kinds.${k} or "`yen.kinds.${k}`";
  sinkLink = k: s: (o: if o == null then "`${s}`" else d.std.sinks.${o}.${s}) (ownerOf k s);
  list = xs: if xs == [ ] then "none" else b.concatStringsSep ", " xs;
  cell = s: b.replaceStrings [ "|" ] [ "\\|" ] s;
  kindSection =
    k:
    (s: ''
      ## `${k}`

      ${d.table
        [ "Property" "Value" ]
        [
          [
            "Declared"
            (kindLink k)
          ]
          [
            "Extends"
            (list (map kindLink s.supers))
          ]
          [
            "Fields"
            (list (map (f: "`${f}`: `${cell s.fields.${f}}`") (b.attrNames s.fields)))
          ]
          [
            "Sinks declared here"
            (list (map (sinkLink k) (declared k)))
          ]
          [
            "Inherited sinks"
            (list (map (sinkLink k) (b.filter (x: !(b.elem x (declared k))) s.sinks)))
          ]
        ]
      }
    '')
      schema.${k};
  # Sinks that std adds to kinds it does not declare (such as `root`).
  foreignKinds = b.filter (k: !(kindDefs ? ${k})) (b.attrNames sinkDefs);
in
{
  yen.page.std-kinds-reference = {
    title = "Std Kinds & Sinks Reference";
    section = yen.section.reference;
    target = "docs/std-kinds-reference.md";
    order = 36;
    summary = "Every kind and sink that `std` declares, with fields, inheritance, and source links.";
    checks = {
      every-std-kind-is-in-the-schema = b.all (k: schema ? ${k}) kindNames;
      every-inherited-sink-has-an-owner = b.all (
        k: b.all (s: ownerOf k s != null) schema.${k}.sinks
      ) kindNames;
    };
    body = ''
      This page lists the ${toString (b.length kindNames)} kinds and the sinks that ${d.std.modules.all} and the std kits declare.
      ${d.std.modules.machines} also exposes `yen.helpers.pkgsFor` to resolve `place.channel.nixpkgs.legacyPackages.<system>`, and ${d.std.modules.nixos} layers automatic NixOS/HM/Darwin flake output and resource bridging on top.
      Fields (including nested `yen.types.record` fields with automatic `opt`/`maybe` defaults via `yen.types.recordWithDefaults`) and inheritance come from the evaluated schema. Each name links to the line that declares it.
      An inherited sink links to the kind that declares it.
      For how sinks flow and reduce, see [Sinks & Reducers](/behavior/sinks-and-reducers/).

      ${b.concatStringsSep "\n" (map kindSection kindNames)}
      ## Sinks on core kinds

      ${d.table [ "Kind" "Sinks added by std" ] (
        map (k: [
          "`${k}`"
          (list (map (s: d.std.sinks.${k}.${s}) (declared k)))
        ]) foreignKinds
      )}
    '';
  };
}
