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
    ../../modules/home/kitty.nix
    ../../modules/home/kero.nix
    ../../modules/home/herdr-app.nix
    ../../modules/home/tmux.nix
    ../../modules/home/rex.nix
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
    ../../modules/home/ai/jcode.nix
    ../../modules/home/ai/pi.nix
    ../../modules/home/ai/pi-web.nix
    # codex：OpenAI 官方 coding agent，`codex login` 走 ChatGPT Plus 订阅额度（不占 API 计费）。
    ../../modules/home/ai/codex.nix
    # Antigravity CLI（`agy`）：Google 的 agent-first coding agent，和 IDE 是两条产品线，
    # 自己 pin 上游 flat 二进制并关掉自更新，见文件头。
    ../../modules/home/ai/antigravity-cli.nix
    # opencode（anomalyco/opencode）：包取上游官方 flake（packages.<system>.opencode），
    # 不走 nixpkgs —— 上游把 bun 依赖固化在 nix/hashes.json 里，见 modules/home/ai/opencode.nix。
    ../../modules/home/ai/opencode.nix
    ../../modules/home/ai/skillshare.nix
    ../../modules/home/browsers.nix
    ../../modules/home/apps.nix
    # t3code / FlClash 暂时不装：FlClash 由下面的 Clash Party 取代，两者的内置自动更新
    # 在 store 里都用不了（升版本改 version + hash 即可）。
    # ../../modules/home/t3code.nix
    # ../../modules/home/flclash.nix
    # Clash Party：固定上游 Electron amd64 DEB；普通用户态安装，不自动授予 TUN 权限。
    ../../modules/home/clash-party.nix
    # stablyai/orca：固定上游 Linux deb 的 Electron AI agent IDE（命令 `orca-ide`）。
    ../../modules/home/orca.nix
    # 只挂 Claude Code 状态栏和节假日清单；本体与 CC Switch 在 apps.nix，
    # settings.json 留给 Claude Code 和 CC Switch 在运行时写入。
    ../../modules/home/claude.nix
    # 人民币汇率脚本（~/.local/bin/cny-rate），claude 状态栏用；pi 的 cny-cost 扩展已移除，
    # 见 modules/home/cny.nix。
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
