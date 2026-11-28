# Start: Overview — Yen in four core words (kinds, scopes, aspects, sinks).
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
  yen.page.overview = {
    title = "Overview";
    section = yen.section.start;
    target = "docs/overview.md";
    order = 10;
    summary = "Learn Yen in four words: kinds, scopes, aspects, and sinks.";
    checks = {
      eval-ok = res.ok;
      studio-deduped =
        res.out.inventory.studio == [
          "git"
          "gimp"
        ];
      reception-has-git = res.out.inventory.reception == [ "git" ];
    };
    body = ''
      Yen models your configuration as plain Nix data and small reactive rules.
      You do not need NixOS to understand it.
      Everything in Yen comes down to four words.

      1. **Kinds** describe the shapes of things in your fleet (`office`, `machine`, `host`, `user`).
      2. **Scopes** form the tree of active instances created by `spawns`.
      3. **Aspects** attach values to scopes where their `at` selector holds.
      4. **Sinks** collect values emitted by aspects and reduce them into outputs.

      Here is a small fleet with two machines in one office.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      Now add three aspects in a second file.
      Both `basics` and `versioned-assets` emit `"git"` to `studio`, and `reduce.set` keeps it once.

      ${d.file ./_files/aspects.nix "modules/aspects.nix"}

      When Yen evaluates those two files together, `result.out` holds the reduced output.

      ${d.value res.out}

      ## Why those four words work well together

      - **Refs replace strings.** `yen.office.berlin` and `yen.aspects.design` are checked references, so typos fail right away.
      - **Rules stay declarative.** `at` compiles into ${d.tupu}-inspired Datalog rules, so aspects can depend on data, tree position, or other aspects.
      - **Outputs stay composable.** Sinks work like ${d.cyclejs} dataflow streams, so child scopes emit upward and parents feed reduced values back down.

      Next, build a real NixOS-shaped fleet in [Getting Started](/start/getting-started/).
    '';
  };
}
