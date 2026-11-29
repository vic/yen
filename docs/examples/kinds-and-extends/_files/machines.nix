{ yen, ... }:
{
  yen.host.rig = {
    gpu = yen.gpu.nvidia;
  };

  yen.mac.book = {
    gpu = yen.gpu.apple;
  };

  # Targets every `machine` (`host` AND `mac`) via `extends` inheritance.
  yen.aspects.common-nix = {
    at = yen.kinds.machine;
    os =
      { machine, ... }:
      {
        networking.hostName = machine.name;
        nix.settings.experimental-features = [
          "nix-command"
          "flakes"
        ];
      };
  };

  # Targets only machines with the checked `yen.gpu.nvidia` reference.
  yen.aspects.nvidia-drivers = {
    at = yen.kinds.machine.where { gpu = yen.gpu.nvidia; };
    nixos.services.xserver.videoDrivers = [ "nvidia" ];
  };
}
