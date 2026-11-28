{ yen, ... }:
{
  # 3. Aspects attach behavior where their `at` selector holds
  yen.aspects.basics = {
    at = yen.kinds.machine;
    packages = "git";
  };

  yen.aspects.design = {
    at = yen.machine.studio;
    packages = "gimp";
  };

  # An aspect can target another aspect directly
  yen.aspects.versioned-assets = {
    at = yen.aspects.design;
    packages = "git";
  };
}
