# Guide: Getting started with Yen (zero boilerplate, directory loading, typed kinds & aspects).
{
  yen,
  yenPkg,
  ...
}:
let
  res = yenPkg.eval (
    {
      yen,
      types,
      reduce,
      ...
    }:
    {
      yen.kinds.host = {
        fields.addr = types.str;
        sinks.packages = {
          reduce = reduce.set;
          into.out =
            { host, packages, ... }:
            {
              packages.${host.name} = packages;
            };
        };
      };

      yen.kinds.root.spawns.host = _: yen.host;

      yen.host.alpha.addr = "10.0.0.1";
      yen.host.beta.addr = "10.0.0.2";

      yen.aspects.base = {
        at = yen.kinds.host;
        packages = "git";
      };

      yen.aspects.alpha-only = {
        at = yen.host.alpha;
        packages = "htop";
      };
    }
  );
in
{
  yen.page.getting-started = {
    title = "Getting Started";
    section = yen.section.guide;
    target = "docs/getting-started.md";
    order = 10;
    summary = "Build your first typed Yen fleet in 25 lines with zero external dependencies.";
    checks = {
      eval-ok = res.ok;
      alpha-has-both =
        builtins.elem "git" res.out.packages.alpha && builtins.elem "htop" res.out.packages.alpha;
      beta-has-git = res.out.packages.beta == [ "git" ];
    };
    body = ''
      A Yen fleet has three building blocks:

      1. **Kinds** (`yen.kinds.<k>`) declare typed fields, typed sinks, and child spawning (`spawns`).
      2. **Instances** (`yen.<k>.<name>`) populate concrete fleet data.
      3. **Aspects** (`yen.aspects.<name>`) select scopes via `at` and emit values into sinks.

      Pass a directory directly to `yen.eval ./modules` or `yen.mkFlake { inherit inputs; } ./modules` — Yen recursively loads every `*.nix` file while skipping `_`-prefixed files and directories.

      ```nix
      { yen, types, reduce, ... }:
      {
        yen.kinds.host = {
          fields.addr = types.str;
          sinks.packages = {
            reduce = reduce.set;
            into.out = { host, packages, ... }: { packages.''${host.name} = packages; };
          };
        };

        yen.kinds.root.spawns.host = _: yen.host;
        yen.host.alpha.addr = "10.0.0.1";

        yen.aspects.base = {
          at = yen.kinds.host;
          packages = "git";
        };
      }
      ```
    '';
  };
}
