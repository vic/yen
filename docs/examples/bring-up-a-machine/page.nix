# Recipe: bring up new hardware with the `facter`, `disko`, `host-files`, and `dotfiles` kits.
{
  yen,
  yenPkg,
  std,
  ...
}:
let
  b = builtins;
  d = yen.helpers.docs;
  evalWith =
    extra:
    yenPkg.eval {
      args = {
        inherit std;
      };
      modules = [ ./_files/bring-up.nix ] ++ extra;
    };
  res = evalWith [ d.stdOut ];
  strict = evalWith [ ./_files/_strict.nix ];
  typo = evalWith [ ./_files/_typo.nix ];
  # Each reduced element wraps one module; apply it to stub module arguments to read its value.
  unwrap =
    m:
    (
      x:
      if b.isFunction x then
        x {
          lib.mkDefault = v: v;
          config = { };
        }
      else
        x
    )
      (b.head m.imports);
  importsOf = host: b.concatMap (m: (unwrap m).imports or [ ]) res.reduced.nixos."host:${host}";
  rack1Imports = importsOf "rack1";
  anaFiles = b.foldl' (
    acc: m: acc // ((unwrap m).home.file or { })
  ) { } res.reduced.hm."host:rack1/user:ana";
  hasError = r: text: b.any (e: b.match ".*${text}.*" e.error != null) r.errors;
in
{
  yen.page.bring-up-a-machine = {
    title = "Bring Up New Hardware";
    section = yen.section.recipes;
    target = "docs/bring-up-a-machine.md";
    order = 15;
    summary = "Point four kits at one directory each: hardware reports, disk layouts, generated configs, and dotfiles follow every host and user without per-host imports.";
    checks = {
      eval-ok = res.ok;
      rack1-imports-its-disk-layout-and-generated-config =
        b.elem ./_files/_machines/disko/rack1.nix rack1Imports
        && b.elem ./_files/_machines/hosts/rack1/hardware-configuration.nix rack1Imports;
      rack1-uses-its-facter-report =
        res.out.nixos.rack1.hardware.facter.reportPath == ./_files/_machines/facter/rack1.json;
      rack2-gets-nothing-until-its-files-exist = importsOf "rack2" == [ ] && res.out.nixos.rack2 == { };
      ana-git-config-comes-from-the-repo =
        anaFiles.".config/git/config".source == ./_files/_dots/git/config;
      strict-rejects-rack2-without-report-and-layout =
        !strict.ok
        && hasError strict "disko config for `rack2` not found"
        && hasError strict "facter report `rack2.json` not found";
      dotfile-typo-is-caught = !typo.ok && hasError typo "dotfile `fish/config.fsh`";
    };
    body = ''
      A new machine arrives with three files: a `nixos-facter` hardware report, a Disko disk layout, and sometimes a `hardware-configuration.nix`.
      Its user brings dotfiles.
      Each of the four kits below reads one directory and finds the file of each host by name, so adding a host is adding files, never editing imports.

      ${d.file ./_files/bring-up.nix "modules/bring-up.nix"}

      The repository holds one file per host in each directory:

      ${d.code "text" ''
        modules/_machines/facter/rack1.json
        modules/_machines/disko/rack1.nix
        modules/_machines/hosts/rack1/hardware-configuration.nix
        modules/_dots/git/config
      ''}

      `rack1` gets its report path, its disk layout, and its generated config.
      `rack2` has no files yet, so the kits add nothing to it and the fleet still evaluates:

      ${d.output "nix eval .#nixos.rack1.hardware + imports of rack1 and rack2" {
        rack1Report = res.out.nixos.rack1.hardware.facter.reportPath;
        inherit rack1Imports;
        rack2Imports = importsOf "rack2";
      }}

      ${d.std.kits.disko} only imports the layout file.
      Add the Disko NixOS module yourself (or pass it as `settings.diskoModule`), so the kit never pins a Disko version.

      ## Refuse to deploy an incomplete machine

      In production a host without a report or a layout is a mistake.
      Bind the same kits with `strict = true` and the fleet fails with one error per missing file:

      ${d.file ./_files/_strict.nix "modules/strict.nix"}

      ${d.output "nix eval --json .#yen.errors" (map (e: e.error) strict.errors)}

      ## Dotfiles are checked before they are linked

      ${d.std.kits.dotfiles} adds a `dots` sink to every user.
      Each entry maps a home path to a file under `settings.root`.
      Set `checkoutDir` to link live files from a checkout instead of store copies.
      A path that does not exist is an eval error, not a broken symlink after activation:

      ${d.file ./_files/_typo.nix "modules/typo.nix"}

      ${d.output "nix eval --json .#yen.errors" (map (e: e.error) typo.errors)}

      Next, connect machines to each other in [Mesh, Build Farm & Backups](/recipes/mesh-builds-and-backups/).
    '';
  };
}
