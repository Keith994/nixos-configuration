{ ... }:

{
  # KDE Connect（手机 ↔ 本机）：通知同步、剪贴板、文件互传、多媒体控制、找手机。
  # 和 modules/home/android.nix 的 scrcpy 互补 —— scrcpy 管画面镜像与反向控制，
  # KDE Connect 管那些「不用看画面」的场景。
  #
  # 用 nixpkgs 自带的 programs.kdeconnect 模块，它只做两件事：把 kdePackages.kdeconnect-kde
  # 装进系统闭包，以及放行 TCP/UDP 1714-1764 —— 手机是主动连进来的，防火墙默认全拦时
  # 手机发现不到本机（和 base.nix 里 LocalSend 的 53317 是同一类坑）。
  # daemon 常驻由用户级 systemd 负责，见 modules/home/kdeconnect.nix。
  programs.kdeconnect.enable = true;
}
