# Kit `dotfiles`: validates declared dotfile paths at eval time and switches cleanly between store copies and live symlinks.
{
  yen,
  types,
  reduce,
  ...
}:
let
  b = builtins;
in
{
  yen.kinds.user.sinks.dots = {
    reduce = reduce.merge;
    allowOrphan = true;
  };

  yen.kits.dotfiles.roles.user = {
    settings = {
      root = types.path;
      checkoutDir = types.maybe types.str;
    };
    cycle =
      { dots, settings, ... }:
      (missing: {
        errors = map (
          rel: "dotfile `${rel}` declared in `dots` does not exist under configured root"
        ) missing;
        hm =
          { config, ... }:
          {
            home.file = b.mapAttrs (
              _: rel:
              if settings.checkoutDir != null then
                { source = config.lib.file.mkOutOfStoreSymlink "${settings.checkoutDir}/${rel}"; }
              else
                { source = settings.root + "/${rel}"; }
            ) dots;
          };
      })
        (b.filter (rel: !(b.pathExists (settings.root + "/${rel}"))) (b.attrValues dots));
  };
}
