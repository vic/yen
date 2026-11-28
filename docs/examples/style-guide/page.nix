# Project: Style guide for fleet authors writing idiomatic Yen modules.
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
  yen.page.style-guide = {
    title = "Style Guide";
    section = yen.section.project;
    target = "docs/style-guide.md";
    order = 10;
    summary = "Write clean Yen fleets: typed refs instead of string tags, one `let` per file, lifted tree requests, and readable helpers.";
    checks = {
      eval-ok = res.ok;
      api-resolves-web = res.out.nixos.api.networking.extraHosts == "192.0.2.11 web";
      web-resolves-api = res.out.nixos.web.networking.extraHosts == "192.0.2.10 api";
    };
    body = ''
      A Yen fleet stays easy to read when every file does one job:

      1. **Separate schema, data, and behavior.** Put `yen.kinds` in one file, `yen.<kind>.<name>` instances in host/user files, and `yen.aspects` by feature.
      2. **Always use refs, never string tags.** Replace `"prod"` or `"nvidia"` with a data-only kind (`yen.kinds.env = { }; yen.env.prod = { };`).
      3. **Name selectors once in `yen.helpers`.** If two aspects share a condition, give it a readable name instead of repeating `at.all [...]`.
      4. **Lift Tree Driver requests to the top `let`.** Write `allHosts = { instances = yen.kinds.host; };` once, then pass it to both `tree = [ allHosts ];` and `tree.select allHosts`.
      5. **Keep one `let` at the top of each file.** Avoid `rec`, `with`, and nested `let` blocks. Every name stays easy to read.

      ${d.file ./_files/idiomatic.nix "modules/idiomatic.nix"}

      Verify the fleet and inspect the generated `/etc/hosts` entries with `nix eval .#nixos`:

      ${d.output "nix eval .#nixos" res.out.nixos}

      For contributor coding standards inside Yen's own repository, read [Contributing to Yen](/project/contributing/).
    '';
  };
}
