{ username, ... }:

{
  imports = [
    ../../modules/home/cli.nix
    # 终端的 `open`：按文件类型挑程序（文本进 nvim、图片 imv、音视频 mpv，其余走 xdg-open）。
    ../../modules/home/open.nix
    ../../modules/home/git.nix
    ../../modules/home/shell.nix
    ../../modules/home/starship.nix
    ../../modules/home/nvim.nix

    ../../modules/home/ghostty.nix
    ../../modules/home/foot.nix
    ../../modules/home/tmux.nix
    ../../modules/home/media.nix
    ../../modules/home/devtools.nix
    # python：uv 管解释器 + direnv 的 use_uv 按目录激活 .venv，入口是 py-pin <版本>
    ../../modules/home/python.nix
    ../../modules/home/yazi.nix
    ../../modules/home/niri.nix
    ../../modules/home/umbriel.nix
    ../../modules/home/noctalia.nix
    ../../modules/home/rime.nix
    ../../modules/home/ai/deepseek-harness.nix
    ../../modules/home/ai/pi.nix
    ../../modules/home/ai/billion-context.nix
    # codex：OpenAI 官方 coding agent，`codex login` 走 ChatGPT Plus 订阅额度（不占 API 计费）。
    ../../modules/home/ai/codex.nix
    ../../modules/home/browsers.nix
    ../../modules/home/apps.nix
    # t3code：nixpkgs 停在 0.1.8，这里 pin 上游 0.1.12 的官方 deb（解包 + autoPatchelf）。
    ../../modules/home/t3code.nix
    # FlClash：26.05 只有 0.8.92、unstable 已删包，所以自己 pin 上游 0.9.3 的 deb（同 dbx.nix 套路）；
    # 内置自动更新在 store 里用不了，升版本改 version + hash 即可。
    ../../modules/home/flclash.nix
    # Clash Party：固定上游 Electron amd64 DEB；普通用户态安装，不自动授予 TUN 权限。
    ../../modules/home/clash-party.nix
    # 只挂 ~/.claude/statusline.sh 这一条软链：claude-code 本体在 apps.nix，
    # 它的 settings.json 是仓库外手工文件（bili 会写托管块），不归 HM 管。
    ../../modules/home/claude.nix
    # 人民币换算（~/.local/bin/cny-rate + pi 的 cny-cost 扩展）：claude 状态栏和 pi 共用
    # 同一份汇率缓存，见 modules/home/cny.nix。
    ../../modules/home/cny.nix
    # vscode 单独建模块：nixpkgs 26.05 与 unstable 都只有 1.144.0，
    # 1.146.0 是自己 overrideAttrs 顶上去的（见文件头注释）。
    ../../modules/home/vscode.nix
    ../../modules/home/wechat.nix
    ../../modules/home/fontconfig.nix

    # 按用途分组的命令行工具（每个文件一个主题、里面若干包）。抓包那两个
    # （tcpdump / wireshark）不在这里：它们要 setcap wrapper + 用户组，
    # 属于系统层，见 modules/nixos/packet-capture.nix。
    ../../modules/home/edge.nix
    ../../modules/home/iot.nix
    ../../modules/home/network.nix
    # 手机投屏 / 反向控制：scrcpy + adb（udev 权限由 systemd uaccess 规则兜住，见文件头）。
    ../../modules/home/android.nix
    # KDE Connect：通知 / 剪贴板 / 文件互传（daemon 由 systemd user 服务拉起）。
    ../../modules/home/kdeconnect.nix

    # 两个数据库客户端，都因为 nixpkgs 里没有能直接用的包而各自建模块：
    #   dbeaver-ee.nix —— DBeaver **企业版** 26.1.0（闭源、要自己填 license key）。
    #     不能用 pkgs.dbeaver-bin：那个 derivation 的 url 写死了 CE 的 GitHub releases，
    #     而且版本是 26.2.0。EE 走 downloads.dbeaver.net/enterprise/<ver>/。
    #   sqlkit.nix —— SqlKit（Tauri 2 / Apache-2.0），nixpkgs 查无此包，解上游 deb。
    #   dbx.nix —— DBX（Tauri 2 / Apache-2.0），同上：解上游 deb，不走它家那个
    #     从源码编的 flake（见文件头注释）。
    ../../modules/home/dbeaver-ee.nix
    ../../modules/home/sqlkit.nix
    ../../modules/home/dbx.nix
  ];

  home.username = username;
  home.homeDirectory = "/home/${username}";

  home.stateVersion = "26.05";

  programs.home-manager.enable = true;
}
