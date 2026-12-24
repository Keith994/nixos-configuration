{ config, ... }:

{
  programs.mosh = {
    enable = true;
    # 手机通过 Tailscale 连接，不在物理网卡上开放 Mosh 端口。
    openFirewall = false;
  };

  networking.firewall.interfaces.${config.services.tailscale.interfaceName}.allowedUDPPortRanges = [
    {
      from = 60000;
      to = 61000;
    }
  ];

  services.openssh = {
    enable = true;
    openFirewall = true;

    settings = {
      PasswordAuthentication = true;
      KbdInteractiveAuthentication = true;
      PermitRootLogin = "no";
    };
  };
}
