# Model: Kinds, `extends` inheritance, and data-only ref enums driving real OS config.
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
    summary = "Share NixOS and nix-darwin config via `extends` and drive hardware modules with checked ref enums.";
    checks = {
      eval-ok = res.ok;
      rig-got-nvidia-and-tz =
        res.out.os.rig.hardware.nvidia.open
        && res.out.os.rig.networking.hostName == "rig.example.com"
        && res.out.os.rig.time.timeZone == "UTC";
      book-got-shared-os-only =
        res.out.os.book.networking.hostName == "book.example.com" && !(res.out.os.book ? hardware);
    };
    body = ''
      String tags like `gpu = "nvidia"` silently fail when mistyped or renamed.
      In Yen, declare a data-only kind for fixed hardware or environment choices.
      Use `extends` to share fields and sinks across NixOS hosts and macOS machines.

      ${d.file ./_files/model.nix "modules/model.nix"}

      - `yen.kinds.gpu = { };` has no `spawns` entry, so it acts as a checked ref enum (`yen.gpu.nvidia`).
      - `yen.kinds.host.extends = yen.kinds.machine;` lets one `all-machines` aspect configure every NixOS host and every macOS machine at once.

      ${d.file ./_files/machines.nix "modules/machines.nix"}

      Evaluating both files produces the exact OS config for each machine:

      ${d.value res.out.os}

      Use `yen.lib.same a b` whenever you need to compare two refs in Nix.
      Next, see how Yen checks field types and redacts secrets in [Types, Defaults & Secrets](/model/types-and-defaults/).
    '';
  };
}
