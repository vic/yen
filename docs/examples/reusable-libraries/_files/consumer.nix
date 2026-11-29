{ yen, ... }:
{
  # Consumer's personal fleet: imports the shared library and adds only local hosts & choices.
  yen.user.alice = {
    email = "alice@example.org";
    # Opt in to the library's Rust capability.
    use = [ yen.aspects.lib-dev-rust ];
  };

  yen.user.bob = {
    email = "bob@example.org";
    # Opt out of the library's default zsh feature without forking the library.
    drop = [ yen.aspects.lib-shell-defaults ];
  };

  yen.host.workstation = {
    addr = "198.51.100.10";
    users = [
      yen.user.alice
      yen.user.bob
    ];
    # Tune the library's SSH port for this host only.
    use = [ (yen.aspects.lib-ssh { port = 2222; }) ];
  };
}
