# Kit `hardening`: opt-in server security guardrails (cloud IMDS blocking, encrypted-swap assertion, kernel network sysctl, zram swap, and non-ingress public-port check).
{ yen, ... }:
let
  b = builtins;
  hasPrefix =
    pre: s: b.stringLength s >= b.stringLength pre && b.substring 0 (b.stringLength pre) s == pre;
  isEncryptedSwap =
    s: (s.randomEncryption.enable or false) || hasPrefix "/dev/mapper/" (s.device or "");
  imdsTable = {
    family = "ip";
    content = ''
      chain output {
        type filter hook output priority filter; policy accept;
        ip daddr 169.254.169.254 meta skuid != 0 counter drop
      }

      chain forward {
        type filter hook forward priority filter; policy accept;
        ip daddr 169.254.169.254 counter drop
      }
    '';
  };
in
{
  yen.kits.hardening.roles.machine = {
    min = 1;
    settings = {
      blockImds = yen.types.opt yen.types.bool false;
      encryptedSwapOnly = yen.types.opt yen.types.bool false;
      kernelNetwork = yen.types.opt yen.types.bool false;
      zramSwap = yen.types.opt yen.types.bool false;
      denyPublicTcp = yen.types.opt yen.types.bool false;
    };
    cycle =
      {
        machine,
        settings,
        firewall,
        ...
      }:
      (publicTcp: {
        errors =
          if settings.denyPublicTcp && publicTcp != [ ] then
            [
              (
                (
                  portText:
                  "hardening: host `${machine.name}` exposes public TCP ports (${portText}) while `denyPublicTcp = true`"
                )
                  (b.concatStringsSep ", " (map toString publicTcp))
              )
            ]
          else
            [ ];
        nixos =
          {
            lib,
            config ? { },
            ...
          }:
          (
            if settings.blockImds then
              {
                networking.nftables = {
                  enable = lib.mkDefault true;
                  tables.yen_imds_block = imdsTable;
                };
              }
            else
              { }
          )
          // (
            if settings.encryptedSwapOnly then
              {
                assertions = [
                  {
                    assertion = b.all isEncryptedSwap (config.swapDevices or [ ]);
                    message = "hardening: swap devices must use randomEncryption or encrypted /dev/mapper devices";
                  }
                ];
              }
            else
              { }
          )
          // (
            if settings.kernelNetwork then
              {
                boot.kernel.sysctl = {
                  "net.ipv4.tcp_syncookies" = lib.mkDefault 1;
                  "net.ipv4.conf.all.rp_filter" = lib.mkDefault 1;
                  "net.ipv4.conf.default.rp_filter" = lib.mkDefault 1;
                  "net.ipv4.conf.all.accept_redirects" = lib.mkDefault 0;
                  "net.ipv4.conf.default.accept_redirects" = lib.mkDefault 0;
                  "net.ipv4.conf.all.log_martians" = lib.mkDefault 1;
                };
              }
            else
              { }
          )
          // (if settings.zramSwap then { zramSwap.enable = lib.mkDefault true; } else { });
      })
        (b.concatMap (r: r.tcp or [ ]) firewall);
  };
}
