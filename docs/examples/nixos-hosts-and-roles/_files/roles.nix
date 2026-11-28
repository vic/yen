{
  yen,
  at,
  ...
}:
{
  yen.aspects.base = {
    at = yen.kinds.host;
    nixos.services.openssh.enable = true;
  };

  yen.aspects.laptop-power = {
    at = yen.kinds.host.where { form = yen.form.laptop; };
    nixos.services.upower.enable = true;
  };

  yen.aspects.arm-boot = {
    at = yen.kinds.host.where { arch = yen.arch.aarch64; };
    nixos.boot.loader.generic-extlinux-compatible.enable = true;
  };

  # Compose aspects cleanly with `at.all` and `at.not`
  yen.aspects.wayland-desktop = {
    at = at.all [
      (yen.kinds.host.where { gui = true; })
      (at.not yen.aspects.arm-boot)
    ];
    nixos.programs.niri.enable = true;
  };
}
