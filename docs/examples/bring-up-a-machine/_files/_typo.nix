# A typo in a dotfile path is caught at eval time, before anything is linked.
{ yen, ... }:
{
  yen.aspects.ana-fish = {
    at = yen.user.ana;
    dots.".config/fish/config.fish" = "fish/config.fsh";
  };
}
