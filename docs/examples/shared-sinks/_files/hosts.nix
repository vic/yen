{ yen, ... }:
{
  yen.kinds.host.fields.sshKey = yen.types.maybe yen.types.str;
  yen.kinds.root.sinks.sshKeys.reduce = yen.reduce.list;

  yen.host.workstation.sshKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAliceWorkstation";
  yen.host.homelab = { };

  yen.aspects.workstation-key = {
    at = yen.host.workstation;
    sshKeys = { host, ... }: host.sshKey;
  };

  yen.aspects.homelab-ssh = {
    at = yen.host.homelab;
    nixos =
      { sshKeys, ... }:
      {
        users.users.alice.openssh.authorizedKeys.keys = sshKeys;
      };
  };
}
