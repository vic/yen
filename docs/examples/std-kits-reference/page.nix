# Reference: every kit in `std/kits/`, generated from the kit files themselves.
{
  yen,
  yenPkg,
  std,
  rootDir,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  splitLines = s: b.filter b.isString (b.split "\n" s);
  # A kit file evaluated for its declarations only: `yen` holds the real API, other arguments stay unforced.
  kitFile =
    path:
    (f: f (b.mapAttrs (_: _: null) (b.functionArgs f) // { yen = yenPkg; })) (
      yenPkg.loader.self._meta.importFile path
    );
  kitDecl = name: (kitFile std.kits.${name}).yen.kits.${name};
  # The first line of a kit file: "# Kit `name`: <summary>"
  headerOf =
    name:
    b.match "# Kit `${name}`: (.*)" (
      b.head (splitLines (b.readFile (rootDir + "/std/kits/${name}.nix")))
    );
  summaryOf = name: (m: if m == null then "" else b.head m) (headerOf name);
  cell = s: b.replaceStrings [ "|" ] [ "\\|" ] s;
  fieldCell =
    fields:
    if fields == { } then
      "none"
    else
      b.concatStringsSep "<br/>" (
        map (
          n:
          (t: "`${n}`: `${cell t.name}`" + (if t.hasDefault then " = `${cell (b.toJSON t.default)}`" else ""))
            fields.${n}
        ) (b.attrNames fields)
      );
  countCell =
    role:
    b.concatStringsSep ", " (
      (if role ? min then [ "min ${toString role.min}" ] else [ ])
      ++ (if role ? max then [ "max ${toString role.max}" ] else [ ])
    );
  roleRow = role: decl: [
    "`${role}`"
    (if countCell decl == "" then "any" else countCell decl)
    (fieldCell (decl.settings or { }))
    (fieldCell (decl.exports or { }))
  ];
  # Kits that a bundle kit imports, as links.
  bundled =
    name:
    b.filter (k: b.elem std.kits.${k} ((kitFile std.kits.${name}).imports or [ ])) (
      b.attrNames std.kits
    );
  kitSection =
    name:
    (decl: ''
      ## `${name}`

      ${d.std.kits.${name}}: ${summaryOf name}
      ${if (decl.slots or { }) == { } then "" else "\n**Slots (`.bind`)**: ${fieldCell decl.slots}\n"}
      ${d.table [ "Role" "Count" "Settings" "Exports" ] (
        map (r: roleRow r decl.roles.${r}) (b.attrNames decl.roles)
      )}
      ${
        if bundled name == [ ] then
          ""
        else
          "\nBundles ${b.concatStringsSep ", " (map (k: d.std.kits.${k}) (bundled name))} through `parts`.\n"
      }'')
      (kitDecl name);
  kitNames = b.attrNames std.kits;
in
{
  yen.page.std-kits-reference = {
    title = "Std Kits Reference";
    section = yen.section.reference;
    target = "docs/std-kits-reference.md";
    order = 32;
    summary = "Every kit in `std/kits/` with its roles, bindable slots, settings, defaults, and exports, read from the kit files.";
    checks = {
      every-kit-has-a-summary = b.all (n: headerOf n != null) kitNames;
      every-kit-has-roles = b.all (n: (kitDecl n).roles or { } != { }) kitNames;
      homelab-bundles-three-kits =
        bundled "homelab" == [
          "borg"
          "monitoring"
          "sshd"
        ];
      core-kits-expose-bindable-slots = b.all (n: ((kitDecl n).slots or { }) != { }) [
        "caddy"
        "postgres"
        "sshd"
        "tailscale"
      ];
    };
    body = ''
      This page lists the ${toString (b.length kitNames)} kits that `std` ships.
      The roles, bindable `slots`, settings, and exports come from the kit files, so this page cannot drift from the code.
      A setting with a default shows it after `=`. Every kit name links to its source file, and kits with `slots` can be rebound with `std.kits.<name>.bind { ... }`.
      For a guided tour with a working example, see [Built-In Kits Catalog](/std/standard-kits/).

      ${b.concatStringsSep "\n" (map kitSection kitNames)}
    '';
  };
}
