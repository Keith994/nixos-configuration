{
  # Tailscale：常驻的 tailscaled 由 systemd 管（不是 docker，因为要接管路由/接口）。
  #
  # 只开服务，不做自动登录：认证信息（auth key / 网页登录）属于账号凭据，不入公开仓库，
  # 首次需要手工 `sudo tailscale up`（或 `--auth-key=`）一次，之后状态落在
  # /var/lib/tailscale/（仓库外，受 nix GC 之外的持久化保护）。
  #
  # nixpkgs 的模块自己会把 tailscale0 加进 networking.firewall.trustedInterfaces，
  # 所以本机原有防火墙（base.nix 里只放行 53317）不用为它额外开口子。
  # 需要当出口/子网路由时再单独开 useRoutingFeatures，别顺手打开。
  services.tailscale.enable = true;

  # 只让 tailscaled 的 HTTP(S) 连接使用 Clash Party，不影响其他程序或 UDP 直连。
  # Clash Party 的 mixed-port 需设为 10800；代理未运行时相关连接可能失败。
  systemd.services.tailscaled.environment = {
    HTTP_PROXY = "http://127.0.0.1:10800";
    HTTPS_PROXY = "http://127.0.0.1:10800";
    NO_PROXY = "localhost,127.0.0.1,::1";
  };

  # CLI 走 sudo（`sudo tailscale status` / `sudo tailscale up`）：单人机器，不值得为它
  # 再给 keith 加一个组或 sudoers 规则。
}
