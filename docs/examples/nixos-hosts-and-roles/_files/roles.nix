{
  yen,
  ...
}:
{
  # Every laptop gets TLP power management and Wi-Fi.
  yen.aspects.laptop-power = {
    at = yen.kinds.host.where { form = yen.form.laptop; };
    nixos = {
      services.tlp.enable = true;
      networking.networkmanager.enable = true;
    };
  };

  # Any non-server machine gets PipeWire audio.
  yen.aspects.desktop-audio = {
    at = yen.at.all [
      yen.kinds.host
      (yen.at.not (yen.kinds.host.where { form = yen.form.server; }))
    ];
    nixos.services.pipewire.enable = true;
  };

  # Any machine with an NVIDIA GPU gets NVIDIA drivers automatically.
  yen.aspects.nvidia = {
    at = yen.kinds.host.where { gpu = yen.gpu.nvidia; };
    nixos.services.xserver.videoDrivers = [ "nvidia" ];
  };

  # Servers stay headless and enable SSH.
  yen.aspects.headless-server = {
    at = yen.kinds.host.where { form = yen.form.server; };
    nixos.services.openssh.enable = true;
  };
}
