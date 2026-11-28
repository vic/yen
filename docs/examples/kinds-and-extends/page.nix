# Model: Kinds, `extends` inheritance, data-only enum kinds, and ref identity.
{
  yen,
  yenPkg,
  ...
}:
let
  d = yen.helpers.docs;
  res = yenPkg.eval ./_files;
in
{
  yen.page.kinds-and-extends = {
    title = "Kinds, Inheritance & Ref Enums";
    section = yen.section.model;
    target = "docs/kinds-and-extends.md";
    order = 10;
    summary = "Model domain hierarchies with `extends` and replace string enums with data-only kinds.";
    checks = {
      eval-ok = res.ok;
      rig-inherited-and-matched =
        res.out.tags.rig == [
          "node-rig"
          "nvidia"
        ];
      book-inherited = res.out.tags.book == [ "node-book" ];
    };
    body = ''
      A **kind** defines a typed category of things in your fleet.
      Whenever a value belongs to a fixed set of choices, declare a data-only kind instead of using strings.

      ${d.file ./_files/model.nix "modules/model.nix"}

      Notice two things about `gpu` and `machine`:

      - `yen.kinds.gpu = { };` has no `spawns` entry, so it never enters the scope tree.
        It acts as a checked enum where `yen.gpu.nvidia` is a typed reference.
        A typo fails right away with close-match suggestions.
      - `yen.kinds.host.extends = yen.kinds.machine;` copies all fields and sinks from `machine`.
        It also makes `at = yen.kinds.machine` match every `host` and every `mac`.

      ${d.file ./_files/machines.nix "modules/machines.nix"}

      Evaluating both files produces:

      ${d.value res.out}

      To compare two references inside Nix expressions, use `yen.lib.same a b`.
      Next, see every field type and secret redaction in [Types, Defaults & Secrets](/model/types-and-defaults/).
    '';
  };
}
