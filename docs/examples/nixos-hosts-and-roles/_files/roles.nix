{
  yen,
  at,
  ...
}:
{
  yen.aspects.base = {
    at = yen.kinds.host;
    features = "openssh";
  };

  yen.aspects.role-portable = {
    at = yen.kinds.host.where { form = yen.form.laptop; };
    features = "upower";
  };

  yen.aspects.role-arm = {
    at = yen.kinds.host.where { arch = yen.arch.aarch64; };
    features = "extlinux";
  };

  # Roles compose with other roles via `at.all` and `at.not`
  yen.aspects.role-workstation = {
    at = at.all [
      (yen.kinds.host.where { gui = true; })
      (at.not yen.aspects.role-arm)
    ];
    features = "wayland";
  };
}
