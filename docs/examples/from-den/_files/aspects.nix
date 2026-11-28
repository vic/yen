{ yen, ... }:
{
  # Den `includes` -> `use`, Den `provides.to-users` -> `on.user`
  yen.aspects.workstation = {
    at = yen.host.igloo;
    use = [ yen.aspects.ssh ];
    on.user.use = [ yen.aspects.dev-shell ];
  };

  yen.aspects.ssh.firewall = 22;

  # Den user quirk bubbling up to host firewall -> emit `firewall` directly from the user aspect
  yen.aspects.dev-shell = {
    hm.shell = "fish";
    firewall = 3000;
  };
}
