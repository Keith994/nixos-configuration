{ pkgs, ... }:

{
  # 手机投屏 / 反向控制：scrcpy（USB 或局域网，画面 + 鼠标键盘 + 音频 + 剪贴板）。
  #
  # 为什么不用额外 udev 规则 / adbusers 组：nixpkgs 26.05 已经删掉 `programs.adb` 模块和
  # `android-udev-rules` 包（求值会报 "superseded by built-in systemd uaccess rules"），
  # systemd 自带的 70-uaccess.rules 会按 USB interface class 给 ADB / fastboot 设备打
  # uaccess 标签（`ENV{ID_DEBUG_APPLIANCE}=="?*", TAG+="uaccess"`），所以普通用户直接
  # `adb devices` 就能看到手机，前提是当前会话在本地活跃 seat 上（greetd 起的 niri 满足）。
  #
  # android-tools 是给 adb / fastboot 手工排查用的（scrcpy 自己已经把 adb 包进 PATH 了）：
  #   adb devices / adb pair <ip:port> / adb tcpip 5555 / scrcpy --tcpip=<ip>
  # scrcpy 走 SDL2，niri（Wayland）下直接能开窗；声音经 pipewire 转给本机（Android 11+）。
  # 局域网无线调试不要经过 GUI.for.SingBox 的 TUN/mixed-port 10800 —— adb 直连手机 IP。
  home.packages = with pkgs; [
    scrcpy
    android-tools
  ];
}
