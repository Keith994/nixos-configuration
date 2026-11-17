{ pkgs, ... }:

{
  # kdeconnectd 必须常驻：手机是主动连过来的（TCP/UDP 1714-1764），daemon 没跑就发现不了
  # 本机，光装包 + 开防火墙不够。niri 会话里没有 Plasma 那套 autostart，所以自己挂一个
  # systemd user 服务；挂 default.target 而不是 graphical-session.target，避免依赖合成器
  # 是否真的把那个 target 拉起来。
  #
  # kdeconnect-app（GUI / 托盘）不放进 niri 启动项：它会开一个窗口，而托盘只是锦上添花。
  # 需要时手动 `kdeconnect-app`。
  #
  # 配对：手机装 KDE Connect、和本机在同一网段（代理的 TUN 别劫持 1714-1764，本机防火墙
  # 已放行），然后 `kdeconnect-cli -l` 看设备 id、`kdeconnect-cli --pair -d <id>`，
  # 手机端确认。剪贴板同步 / 远程输入这类功能依赖桌面集成（Plasma 之外的 Wayland
  # 合成器上可能不生效），通知、文件互传、多媒体控制不依赖合成器，是主力用途。
  systemd.user.services.kdeconnectd = {
    Unit = {
      Description = "KDE Connect daemon";
      After = [ "dbus.socket" ];
    };
    Service = {
      ExecStart = "${pkgs.kdePackages.kdeconnect-kde}/bin/kdeconnectd";
      Restart = "on-failure";
    };
    Install.WantedBy = [ "default.target" ];
  };
}
