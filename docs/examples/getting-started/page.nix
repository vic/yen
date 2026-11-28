# Start: Getting started with Yen in three small files (automatic directory loading, typed kinds, aspects).
{
  yen,
  yenPkg,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  res = yenPkg.eval ./_files;
in
{
  yen.page.getting-started = {
    title = "Getting Started";
    section = yen.section.start;
    target = "docs/getting-started.md";
    order = 20;
    badge = "start here";
    summary = "Build your first typed Yen fleet in three small files with automatic directory loading.";
    checks = {
      eval-ok = res.ok;
      alpha-has-both = b.elem "git" res.out.packages.alpha && b.elem "htop" res.out.packages.alpha;
      beta-has-git = res.out.packages.beta == [ "git" ];
    };
    body = ''
      Start with three small files inside a `modules/` folder.
      You do not need an importer library.
      Passing `./modules` directly to `yen.eval` or `yen.mkFlake` loads every `*.nix` file recursively and skips `_`-prefixed files and folders.

      First, declare a `host` kind with one typed field and one sink.

      ${d.file ./_files/fleet.nix "modules/fleet.nix"}

      Next, declare two hosts.
      Notice a plain data file does not even need a function header.

      ${d.file ./_files/hosts.nix "modules/hosts.nix"}

      Now add two aspects that send packages into the `packages` sink.

      ${d.file ./_files/aspects.nix "modules/aspects.nix"}

      Call `yen.eval ./modules` (or `yen.mkFlake { inherit inputs; } ./modules` from `flake.nix`), and Yen evaluates all three files into `result.out`.

      ${d.value res.out}

      ## Try a real NixOS template

      To start with NixOS and Home Manager wired up, initialize the `minimal` template:

      ${d.sh "nix flake init -t github:vic/yen#minimal"}

      Next, see a complete multi-host fleet with invariants and staged edits in [A Fleet on One Page](/start/one-page-fleet/).
    '';
  };
}
