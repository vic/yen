{ yen, ... }:
{
  yen.host.rig.gpu = yen.gpu.nvidia;
  yen.mac.book = { };

  # Matches BOTH `host` and `mac`, and `{ machine, ... }:` fills automatically
  yen.aspects.all-machines = {
    at = yen.kinds.machine;
    os =
      { machine, ... }:
      {
        networking.hostName = machine.fqdn;
        time.timeZone = "UTC";
      };
  };

  # Real NVIDIA driver config driven purely by the ref `yen.gpu.nvidia`
  yen.aspects.nvidia-driver = {
    at = yen.kinds.host.where { gpu = yen.gpu.nvidia; };
    os = {
      hardware.nvidia.open = true;
      services.xserver.videoDrivers = [ "nvidia" ];
    };
  };
}
