{
  yen,
  ...
}:
{
  # Embedded user requests port 8080 upward on the host AND configures Fish in Home Manager.
  yen.aspects.dev-shell = {
    at = yen.user.alice;
    firewall.tcp = [ 8080 ];
    hm.programs.fish.enable = true;
  };

  # Shared across embedded users AND standalone `home` (`yen.cycle.block` prevents OS leaks).
  yen.aspects.git-defaults = {
    at = yen.at.anyOf [
      yen.kinds.user
      yen.kinds.home
    ];
    hm.programs.git.enable = true;
  };
}
