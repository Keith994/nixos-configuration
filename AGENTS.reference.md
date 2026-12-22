# AGENTS.md — nix-config 仓库工作指南

给 AI 编码代理（以及未来的自己）的详细参考。入口在 `AGENTS.md`；按组件检索，不必整份加载。
`dotfiles/nvim/` 下另有一份专门的 `AGENTS.md`，改 nvim 配置时以那份为准。
修改配置就行，说明改动范围和接下来动作，不用验证

## 1. 仓库概览

| 项 | 值 |
| --- | --- |
| 类型 | 单机 NixOS + home-manager flake 配置 |
| 主机 | `nixos-adol`（`networking.hostName = "adol"`） |
| 用户 | `keith`（属组 `wheel`、`networkmanager`、`docker`、`pcap`、`wireshark`；后两个是抓包免 sudo 用的，见 `modules/nixos/packet-capture.nix`） |
| 系统 / stateVersion | `26.11` |
| 输入 | `nixpkgs` → `nixos-26.11`；`home-manager` → `release-26.11`（follows nixpkgs）；`noctalia` → `github:noctalia-dev/noctalia/cachix`（**不** follows，见第 8 节第 14 条）；`zen-browser` → `github:0xc000022070/zen-browser-flake`（两个 follows 都加，见第 8 节第 12 条）；`umbriel` → `git+https://github.com/noctalia-dev/umbriel`（**不** follows，见第 8 节第 33 条）；`luciole` → `git+https://github.com/noctalia-dev/luciole`（**不** follows，见第 8 节第 34 条）；`nixpkgs-unstable` → `nixos-unstable`（**不** follows，只给 wechat、gui-for-singbox、pi 三个包用，见第 8 节第 15、17、19 条）；`nix-cachyos-kernel` → `github:xddxdd/nix-cachyos-kernel/release`（**不** follows，CachyOS 内核用，见第 8 节第 21 条）；`ghostty` → `github:ghostty-org/ghostty`（**不** follows，ghostty 包装上游 flake 的包，见第 8 节第 6 条） |
| 时区 / 桌面 | `Asia/Shanghai` / niri + Noctalia(v5) + noctalia-greeter 登录器；会话选择器里另有 Umbriel（可选测试会话，默认会话仍是 niri，见第 8 节第 33 条） |
| 上游远端 | `git@github.com:Keith994/nixos-configuration.git`（本地目录名是 `~/nix-config`） |

只有**一个** host、**一个**用户。`flake.nix` 里硬编码 `system = "x86_64-linux"`、`username = "keith"`，
通过 `specialArgs` / `home-manager.extraSpecialArgs` 传给所有模块。

### 组件维护约束速查

- **部署与主题**：`nvim`、`ghostty`、`foot`、`kitty`、`niri`、`yazi`、`umbriel` 整目录链接；`mpv` 两个配置、Claude 状态栏和 cny 脚本是单文件链接。foot 要重启 server、kitty 可重载、环境变量需重开会话。fontconfig、`noctalia/config.toml`、tmux、Rime 和 Nix 模块需 rebuild；保留 Rime 的可写复制和清理 `build/default.yaml`。
- **Noctalia**：只忽略实际生成的主题路径，不能用 `**/noctalia*`。全新 clone 后先运行主题以生成 include。继续跟踪 `dotfiles/ghostty/config` 和 `dotfiles/starship/starship.toml.orig`；Starship 运行文件只在缺失时播种，Noctalia state 优先于仓库默认值。
- **flake、内核与工具链**：保留第 1 节各输入的 follows 取舍；单包 unstable 用独立 `pkgsUnstable`，不全局 overlay 或放开 unfree。CachyOS 用 `overlays.pinned`，不改 `overlays.default`；zram 是唯一 swap，不为此改分区。Rust 用 rustup，多版本 Python 用 uv，保留 `pnpm_10` 的 insecure 放行。
- **网络与桌面**：仅 Clash Party 常驻（10800），SmartDNS 的 TCP/UDP 只绑 `127.0.0.1:53`，保留 Tailscale 的 `--accept-dns=false`。微信只在 wrapper 设 `QT_IM_MODULE=fcitx`；保留 `/share/fcitx5`。niri ScreenCast 只为该接口指定 wlr。fontconfig 使用已安装的 family、`qual="first"`、中文组先于拉丁组。
- **DSH**：fnm 官方 Node 与 `pnpmOnly` 不能换普通 nixpkgs Node/pnpm。升级前核对插件 peer；Web 由 user systemd 管 3080，用 `dsh-web-url`，不重复启动（见第 7 节）。
- **私有文件**：`~/.ai-api.zsh`、`~/.config/git/local.conf`、`~/.config/nixos/extra-hosts`、`dotfiles/nvim/lua/plugins/dbs_url/` 不入库。

## 2. 目录结构

```
flake.nix                     # 唯一入口：nixosConfigurations.nixos-adol
flake.lock                    # 输入锁定，只有升级依赖时才该变化
hosts/nixos-adol/
  default.nix                 # 主机装配：imports 列表 + 引导器 / hostName / 用户
  hardware-configuration.nix  # 机器相关，一般不要手改
home/keith/default.nix        # home-manager 入口：imports 列表 + home.* 基础设置
modules/nixos/*.nix           # 系统级模块
modules/home/*.nix            # 用户级模块（home-manager）
modules/home/ai/*.nix         # AI 工具（dsh / pi / bili / codex）
dotfiles/                     # 真实配置文件，按程序分目录
  nvim/  niri/  umbriel/  ghostty/  foot/  tmux/  yazi/  rime/  noctalia/  starship/  fontconfig/  mpv/
openwiki/                     # 生成的知识库（16 页 + 分类 index），正文入库、运行态不入库（见文末 OpenWiki 段）
scripts/                      # 手工小工具（nix-update.sh、mqtt.sh、redis.sh），按需软链进 ~/.local/bin
deploy/                       # 本地服务的 docker compose（不在 Nix 里跑服务）
  mosquitto/                  #   eclipse-mosquitto:2，127.0.0.1:1883 + 9001
  redis/                      #   redis:8.10.3，127.0.0.1:6379，AOF + maxmemory 512m，数据 ~/data/redis
  hindsight/                  #   OpenCode 2 与 Codex 共用的项目记忆 API，127.0.0.1:8888，数据 ~/data/hindsight
```

### 本地服务走 docker，不走 NixOS service（`deploy/`）

这台机器的常驻后端服务统一用 `docker compose` 起在 `deploy/<服务>/docker-compose.yml`，
不写 `services.*`：端口只绑 `127.0.0.1`，数据落在仓库外的 `~/data/<服务>/`（bind mount），
`restart: unless-stopped`。镜像一律带 `docker.m.daocloud.io/` 前缀拉（等价于 Docker Hub 官方库；
library 镜像要写成 `docker.m.daocloud.io/library/<image>`）。

起停用 `scripts/<服务>.sh`（`up|down|restart|logs|ps`，不带参数 = up）。加新服务照抄这个形状：
一个 `deploy/<name>/docker-compose.yml` + 一个 `scripts/<name>.sh`（从 `mqtt.sh` 复制改路径即可）。

Hindsight 用 `scripts/hindsight.sh` 管理。它基于镜像站的 Python 镜像安装固定版本的官方包，内置 pg0；从已加载 `HINDSIGHT_API_LLM_API_KEY` 的终端启动。宿主 `~/data/hindsight` 同时保留数据库和本地向量模型缓存。

一个坑：**bind mount 的属主按主机路径解析**。Redis 镜像以 uid 999 运行，而本机 uid 999 恰好是
NetworkManager 的伪用户 `nm-iodine`（容器里显示成 `redis`）。目录由 docker 首建时属主就是它，
所以**不需要**预先 chown；副作用是 keith 读不到 `~/data/redis/appendonlydir`（700）——
日常用 `docker exec redis redis-cli` 即可。

## 3. 常用命令

```bash
# 应用配置（= shell alias nr）
sudo nixos-rebuild switch --flake ~/nix-config#nixos-adol --impure

# 只构建不切换（= nb）
sudo nixos-rebuild build --flake ~/nix-config#nixos-adol --impure

# 全量检查（= nc）
nix flake check ~/nix-config --impure

# 更新 flake.lock（= nu；不带参数=全部输入，也可只写 input 名，如 `nu nix-cachyos-kernel`）
# 只锁输入、不求值，所以不用 --impure
nix flake update --flake ~/nix-config

# 只做求值的快速回归：能抓出绝大多数类型 / 选项 / import 错误，比 rebuild 快得多
nix eval .#nixosConfigurations.nixos-adol.config.system.build.toplevel.drvPath --impure

# 格式化（仓库使用 nixfmt-rfc-style 风格：2 空格缩进）
nixfmt <file.nix>
```

沙箱提示：`nix` 需要写 `~/.cache/nix` 和 `/nix/store`。被文件沙箱挡住时可加
`XDG_CACHE_HOME=/tmp/nixcache`；若 `/nix/store` 也不可写导致 eval 失败，那是环境限制，不是配置写错了。

求值命令都带 `--impure`：`hosts/nixos-adol/default.nix` 的 `networking.extraHosts` 要读仓库外的
`~/.config/nixos/extra-hosts`（DBeaver 遥测屏蔽 + 内网域名映射，不能进公开仓库）。flake 纯求值禁止读
绝对路径，漏了 `--impure` 会直接 eval 失败；文件不存在同样会失败，新机器先 `touch` 一个空文件即可。
`nu` 只锁输入、不求值，所以不用加。

## 4. 模块清单

### 系统层 `modules/nixos/`

| 文件 | 作用 |
| --- | --- |
| `base.nix` | networkmanager、时区、flakes 实验特性、zram + `vm.swappiness`（唯一 swap，见第 8 节第 18 条）、git/neovim、`allowUnfreePredicate`(google-chrome / obsidian / vscode，vscode 当前未启用)、`permittedInsecurePackages`(pnpm-10.34.0，不放行整个 flake 求值失败，见第 8 节第 24 条)；Cachix + 备用镜像 substituter（noctalia 与 CachyOS 内核，后者见第 8 节第 21 条） |
| `kernel.nix` | CachyOS 内核：`overlays.pinned` + `linuxPackages-cachyos-latest-lto-zen4` + `boot.kernelParams = [ "amd_pstate=active" ]`。**不**替换本仓库 nixpkgs；内核产物走备用镜像缓存，见第 8 节第 21 条 |
| `ssh.nix` | openssh：密码登录开，root 登录关 |
| `shell.nix` | 系统层启用 zsh，并把普通用户 shell 设为 zsh（不影响 root） |
| `fonts.nix` | 字体包都在这：maple-mono.NF-CN（拉丁/终端）、lxgw-wenkai（中文）、nerd-fonts.jetbrains-mono、nerd-fonts.symbols-only。fonts.conf 里点名的 family 必须能在这些包里找到（见第 8 节第 11 条） |
| `icons.nix` | 图标 / 光标主题包：papirus、adwaita（托盘与 symbolic 图标）、`bibata-cursors`（光标本体，装在 system 级是为了 greeter 用户也解析得到，见第 8 节第 16 条）、glib/gsettings-desktop-schemas |
| `compat.nix` | `programs.nix-ld`，用于跑非 Nix 的动态链接二进制；额外塞了 `icu`（mason 的 marksman 这类预编译 .NET 工具要它，见第 8 节第 25 条） |
| `bluetooth.nix` | BlueZ 调优：`hardware.bluetooth.enable` + `main.conf`（`FastConnectable`、重连策略）+ `input.conf`（键鼠 HID）+ 关掉 `btusb` 的 USB 自动挂起、bluetoothd 自动重启。为什么不放在 noctalia.nix 见第 8 节第 28 条 |
| `niri.nix` | `programs.niri` + xwayland-satellite + ozone Wayland 环境变量；`services.gvfs`（Luciole 的回收站/网络位置要靠它，见第 8 节第 34 条）；屏幕共享改走 `xdg.portal.wlr`（nixpkgs 模块默认给的是 portal-gnome + niri 的 Mutter ScreenCast 路径，飞书那类消费端格式协商不上，见第 8 节第 22 条） |
| `umbriel.nix` | `inputs.umbriel` 的 `programs.umbriel`：装包 + 注册一个 `Name=Umbriel` 的 wayland 会话 + portal（纯增量，默认会话仍是 niri，见第 8 节第 33 条）；另把 umbriel 会话的 `FileChooser` 显式指到 `luciole;gtk`（见第 8 节第 34 条） |
| `noctalia.nix` | noctalia shell 需要的系统服务：upower、power-profiles-daemon（wifi 在 base.nix，蓝牙在 `bluetooth.nix`） |
| `greetd.nix` | noctalia-greeter：greetd + `greeter.toml`（tmpfiles）+ AccountsService/polkit（见第 8 节第 8 条） |
| `fcitx5.nix` | fcitx5 + `waylandFrontend`，rime 引擎用 rime-ice；另加 `environment.pathsToLink = [ "/share/fcitx5" ]`，让**客户端自绘**候选框的程序（微信这类静态链接 fcitx5-qt 的）能找到 `default-dark` 主题（见第 8 节第 19 条） |
| `docker.nix` | `virtualisation.docker.enable`（daemon 由 systemd 管，用户组在 host 模块的 `extraGroups` 里声明） |
| `smartdns.nix` | `services.smartdns`：本机 DNS 缓存 / 分流 / 反污染，只绑 `127.0.0.1:53`（TCP+UDP），resolv.conf 经 `networking.resolvconf.extraConfig` 的 `name_servers="127.0.0.1"` 指过来。上游 = 国内 UDP `223.5.5.5` / `119.29.29.29` + 国内 DoH（doh.pub、alidns）+ 海外 DoH（dns.google / cloudflare，`-proxy clash` 走 clash-party 的 10800；代理没起时那几路必然失败，但国内组照常应答）；`.cn` 走国内组，`ts.net` 走 `100.100.100.100`（Tailscale MagicDNS）。`force-AAAA-SOA` 整体关掉 AAAA（本机无 IPv6 默认路由）。**必须**仓库外执行一次 `sudo tailscale set --accept-dns=false`，否则 Tailscale 仍以 exclusive 模式独占 resolv.conf、这层等于没接上（见第 37 条） |
| `packet-capture.nix` | 抓包工具的特权 wrapper：`programs.tcpdump`（挂 cap_net_raw → `pcap` 组）+ `programs.wireshark`（dumpcap 挂 cap_net_raw,cap_net_admin → `wireshark` 组；`package = pkgs.wireshark` 才带 GUI，默认只给 wireshark-cli）。两个组在 host 模块的 `extraGroups` 里，**不进组就只能 sudo 抓** |
| `vmware.nix` | VMware guest 支持 —— **当前没有被任何 host import**，需要时自行加进 `hosts/nixos-adol/default.nix` |
| `todesk.nix` | ToDesk 远程桌面：自己 pin **5.2.3.0**（deb 解包 + buildFHSEnv；上游 EdgeOne 挑战，fetchurl 带浏览器 UA；nixpkgs 只有 4.7.2.0，被控端只抓 X11），设 `GDK_BACKEND=x11` + `GDK_SCALE=2`（4.x/5.x 都不认 niri 的 scale 1.6）+ `LD_LIBRARY_PATH`，再 `services.todesk.enable` 起守护进程。systemd 要 `ReadWritePaths = [ "/var/log" "/tmp" ]`、`PrivateTmp=false`、`HOME=/var/lib/todesk`，否则 5.x 静默 exit 0。unfree，白名单在 `base.nix`。部分弹框闪退是 niri/XWayland 已知限制，见第 8 节第 32 条 |

### 用户层 `modules/home/`

| 文件 | 作用 |
| --- | --- |
| `shell.nix` | zsh：fzf-tab、自动建议、语法高亮、history、别名 `nr/nb/nc/nu/nup/nixcfg`（`nr`/`nb`/`nu`/`nup` 包了代理，`nc` 刻意没包）；`pi` / `opencode` / `dsh` 三个 zsh 函数按 10800 是否在监听给它们注入代理环境（其他进程不受影响）；末尾 `source ~/.ai-api.zsh`（仓库外密钥）；`home.sessionPath` 前插 `~/.local/share/npm-global/bin`（qmd，见第 27 条） |
| `cli.nix` | fzf、zoxide、eza、bat、direnv(+nix-direnv)，以及 ripgrep/fd/jq/htop/btop 等 |
| `open.nix` | 终端的 `open`（`writeShellApplication`）：按 MIME 挑程序 —— 目录→yazi、URL→xdg-open、`text/*` 与源码→nvim(前台)、图片→imv、音视频→mpv、PDF→zathura/mupdf/okular、Office→libreoffice，其余兜底 xdg-open。**程序一律按 PATH 探测、不写进 `runtimeInputs`**（nvim/mpv/imv/yazi 由别的模块装，重复声明会多拉闭包，且 mpv 会绕开 `media.nix` 那个挂了 mpris 的 override）。不直接 alias 到 `xdg-open` 的原因：`~/.config/mimeapps.list` 是仓库外手工文件，里面只有 `image/*`→imv 和 http(s)→Chrome，`text/plain` / Office / pdf 都没默认项（见第 8 节第 10 条） |
| `git.nix` | `programs.git`：main 分支、fetch.prune、editor=nvim、ignore 规则；身份信息从 `~/.config/git/local.conf` include。外加 `programs.gh`（GitHub CLI）：`gitCredentialHelper` 让 https 远程 push/pull 复用 gh 的 token；`package` 换成 `writeShellApplication` wrapper —— **10800 在监听时**才注入 `HTTPS_PROXY`/`HTTP_PROXY`（gh 是 Go 程序，不读 git 的 `http.proxy`，直连时也能用），否则直连。HM 会**无条件**生成 store 版的 `~/.config/gh/config.yml`（`gh config set` 因此报 read-only），这里用 `xdg.configFile."gh/config.yml".enable = mkForce false` 把管理整个关掉 —— gh 自己写 `~/.config/gh/{config,hosts}.yml`，**都不入库**（aliases 会带私有仓库名、hosts 是明文 token） |
| `starship.nix` | starship 提示符；`~/.config/starship.toml` 是指向 `dotfiles/starship/starship.toml` 的 out-of-store 软链（**必须可写**：noctalia 每次换壁纸都往里注入调色板块，所以那个文件被忽略、手写原始版跟踪在 `starship.toml.orig`；activation 在它缺失时从 `.orig` 播种）；`configPath` 必须与文件落点一致（见第 8 节第 2 条） |
| `nvim.nix` | EDITOR/VISUAL=nvim、`vi`/`vim` 别名、编译依赖；`~/.config/nvim` 软链到仓库 |
| `ghostty.nix` | ghostty（包取 `inputs.ghostty` 上游 flake，不走 nixpkgs）+ zsh 集成；整个 `dotfiles/ghostty` **目录** out-of-store 软链（config 里的相对路径 `shader/`、`themes/` 和 noctalia 写的 `themes/noctalia` 都得落在仓库里，见第 5、8 节；上游 flake 的黑屏历史见第 8 节第 6 条） |
| `foot.nix` | 装 `foot` / `footclient`，整个 `dotfiles/foot` 目录 out-of-store 软链到 `~/.config/foot`；server 由 niri 启动项拉起（见第 8 节第 13 条） |
| `kitty.nix` | kitty 终端（`dotfiles/niri/keys.kdl` 的 `Mod+Shift+Return` 启的就是它）：**自己 pin 上游 Release**（当前 0.51.1；26.11 = 0.49.1、unstable = 0.51.0），`overrideAttrs` 只换 `version` / `src` / `goModules.vendorHash`，nixpkgs 那三个 patch 在 0.51.1 上仍打得上。**不用** `programs.kitty` 模块（它无条件写 `~/.config/kitty/kitty.conf`，与整目录软链冲突），改成 `home.packages` + `xdg.configFile."kitty"` 整目录 out-of-store 软链。配置逐条对着 `dotfiles/ghostty/config` 翻，差异见第 8 节第 38 条 |
| `tmux.nix` | tmux，配置用 `builtins.readFile ../../dotfiles/tmux/tmux.conf` |
| `media.nix` | 看图 / 标注 / 播放一组：`pkgs.mpv.override`（挂 `mpvScripts.mpris`，让 noctalia 的媒体组件/媒体键能看到它）+ `dotfiles/mpv/{mpv.conf,input.conf}` 两个**单文件** out-of-store 软链（不整目录链：mpv 往 `~/.config/mpv/watch_later/` 写进度）；`programs.imv`（深色底 + 浮层 + vim 的 `n`/`N` 翻图。**没**配默认打开方式：`~/.config/mimeapps.list` 是仓库外的手工文件，要改直接 `xdg-mime default imv.desktop image/png`）；`programs.satty`（截图标注，只打开已有图片）+ `wl-clipboard`（satty 的 `copy-command` 要 `wl-copy`，顺便给终端用）—— `Mod+Shift+A` 走 `dotfiles/niri/scripts/satty-last.sh` 标注最新一张截图（见第 8 节第 5 条）；`pkgs.mpvpaper` + `pkgs.procps`（视频壁纸，手动开关，见第 8 节第 20 条） |
| `yazi.nix` | yazi + 预览依赖；整个 `dotfiles/yazi` 目录 out-of-store 软链（`ya pack` 装的东西会直接落进仓库，见第 5 节） |
| `niri.nix` | 整个 `dotfiles/niri` 目录 out-of-store 软链（noctalia 的 niri 模板要往这个目录写 `noctalia.kdl` 和 include 行，见第 5 节） |
| `umbriel.nix` | `~/.config/umbriel` → `dotfiles/umbriel` 整目录 out-of-store 软链（noctalia 会写 `noctalia.toml`）；刻意不 import 上游 `homeModules.default`（见第 8 节第 33 条） |
| `noctalia.nix` | `inputs.noctalia` 的 `programs.noctalia` 模块 + `dotfiles/noctalia/config.toml`（构建期 validate，见第 8 节第 14 条） |
| `rime.nix` | 见第 6 节「Rime 特例」 |
| `python.nix` | per-directory python：`uv`（自己管解释器，落在 `~/.local/share/uv/python`）+ 系统兜底的 `python3`（3.13，**只此一个**，多版本靠 uv）+ `py-pin <版本>`（在当前目录写 `.python-version` / `.envrc` 并 `direnv allow`）。direnv 的 `use_uv` 定义在 `~/.config/direnv/lib/uv.sh`，进入目录时按 `.python-version` 创建/重建 `.venv` 并激活。为什么不能像 JDK 那样在 `home.packages` 里堆 python3xx、以及首次下载版本为什么需要代理，见第 8 节第 35 条。这个 `python3` 是 `python3.withPackages (ps: [ ps.playwright ])` —— playwright 是 **import 型**模块，单独把 `python3Packages.playwright` 放进 `home.packages` 只会多一个 `bin/playwright` CLI，裸 `python3` 仍 `ModuleNotFoundError` |
| `devtools.nix` | go / **`rustup`**（rustc / cargo / rust-analyzer / rustfmt / clippy 全由它管，见第 8 节第 26 条）/ nodejs（24.x）/ yarn / **pnpm_10** / lazygit / lazydocker / trash-cli / tree-sitter 等。pnpm 刻意钉 10 而不是默认的 11：外部 pnpm 工程的锁文件多是 `lockfileVersion 9.0`，11 会改写它（10 被 nixpkgs 标成 insecure，放行写在 `base.nix`，见第 8 节第 24 条）。Java 一组：`javaJdk`(jdk21) + `JAVA_HOME`、maven、gradle，外加 **`jdt-language-server`**（nvim 的 jdtls 本体，经 `JDTLS_HOME` 暴露）和 **`google-java-format`**（conform 用），后两个为什么不走 mason 见第 8 节第 23 条。另装 playwright 的**浏览器**：`playwright-driver.selectBrowsers { withFirefox = false; withWebkit = false; }`（= chromium + chromium_headless_shell + ffmpeg），`home.sessionVariables.PLAYWRIGHT_BROWSERS_PATH` 指到那份 store 路径（给 `diagram-design` 的 `export_png.py` 用；python 模块那半在 `python.nix` 的 `withPackages` 里）。两个坑：`browsers-chromium` 把 `withChromiumHeadlessShell` 定成 false，而 playwright ≥1.49 无参 headless launch 要独立的 `chromium_headless_shell_<rev>`，缺了报 "run playwright install"；反之**别**真对 store 目录跑 `playwright install`（只读） |
| `edge.nix` | 容器 / k8s 一组：`programs.k9s`（refreshRate 放宽到 5s + 鼠标滚轮）、HM 的 `services.podman`（**只做 rootless**，不碰 docker socket；`/etc/subuid` 与 setuid `newuidmap` 本机已具备）、`helm` / `kubectl` / `kubectl-convert` / `kubectx`（HM 没有 `programs.helm` / `programs.kubectl`，只能装包） |
| `iot.nix` | 物联网 / 串口 / MQTT / Redis 一组：`mqttui`、`mosquitto`（只要客户端）、**`redis`**（只要 `redis-cli`）、`mbpoll`、`picocom`（keith 不在 `dialout` 组，现在要 sudo）、`socat`。broker 与 Redis server 都不走 NixOS service，统一在 docker 里（见 `deploy/` 那节） |
| `network.nix` | 网络排查一组：`nmap`（connect 扫描不需要特权）、`iperf3`（只当客户端，5201 没放行）、`grpcurl`。抓包那两个在系统层，见 `modules/nixos/packet-capture.nix` |
| `browsers.nix` | 两个浏览器：`programs.chromium` + `pkgs.google-chrome`（强制 Wayland 与 fcitx5 IME）；`inputs.zen-browser` 的 `programs.zen-browser` 模块（beta 通道，命令行 `zen-beta`；nixpkgs 里没有这个包，见第 8 节第 12 条）。两个都**没**抢默认浏览器 |
| `apps.nix` | 没有 `programs.*` 模块、也不需要额外包装参数的 GUI 应用（obsidian、localsend、telegram-desktop、libreoffice-fresh）+ `pkgsUnstable.emacs-pgtk`、`pkgsUnstable.gui-for-singbox`（代理图形壳，见第 8 节第 15 条）。unfree 的要同步 `base.nix` 的白名单；vscode 当前注释掉了。代理那三个壳（GUI.for.SingBox / Clash Party / FlClash）的取舍见下两条与第 15 条 |
| `clash-party.nix` | Clash Party 2.0.5（mihomo-party 系，Electron + 内置 Mihomo 内核，gpl3Only）。nixpkgs 没有这个包，自己 pin 上游 amd64 deb（dpkg 解包 + autoPatchelf），可执行名是 `mihomo-party`（另有一条 `clash-party` 软链）。上游 postinst 会 `setuid` 的 `chrome-sandbox` 被删掉（NixOS 不该在用户 profile 里带 SUID helper，Electron 回退到 user namespace sandbox），所以它**只能**用 mixed-port / 系统代理，TUN 要自己声明式补。**当前唯一常驻的代理前端**：`dotfiles/niri/startup.kdl` 里 `spawn-at-startup "clash-party"` |
| `flclash.nix` | **当前未 import**（`home/keith/default.nix` 里注释掉了）。FlClash 0.9.5（clash-meta / mihomo 系图形壳，Flutter + GTK3，gpl3Plus）。**自己 pin 上游 deb**：26.11 的 `pkgs.flclash` 只有 0.8.92，而 unstable 已经把这个包**删了**（"removed due to low number of users and lack of maintenance"），所以没得选。套路同 `dbx.nix` / `sqlkit.nix`（dpkg 解包 + autoPatchelf + `$ORIGIN` 补回 RUNPATH），见第 8 节第 30 条 |
| `wechat.nix` | 微信：**包**取自 `pkgsUnstable`（26.11 = 4.1.1.4，unstable = 4.1.1.8），并自己套一层 `symlinkJoin` + `wrapProgram --set QT_IM_MODULE fcitx` —— 少了这个变量一个中文都打不进去（见第 8 节第 19 条） |
| `fontconfig.nix` | 把 `dotfiles/fontconfig/fonts.conf` 软链到 `~/.config/fontconfig/fonts.conf`（见第 8 节第 11 条） |
| `t3code.nix` | **当前未 import**（`home/keith/default.nix` 里注释掉了）。T3 Code 0.1.12（t3.codes，coding agent 的 Electron 桌面 GUI）。**自己 pin 上游官方 deb**：nixpkgs（26.11 / nixos-unstable / master）都还停在 0.1.8，而且那条路是从源码构建（fetchPnpmDeps 重拉整个 pnpm store ≈45 分钟，resource-monitor 还要 cargo vendor）。这里 dpkg 解包 + autoPatchelf，保留 deb 的 bundle 布局（只把带空格的 `T3 Code (Beta)` 改成 `t3code`），删掉 `app-update.yml`（store 只读），wrapper 前插 git/gh/codex + `T3CODE_CLOUDFLARED_PATH`，见第 8 节第 36 条 |
| `claude.nix` | 两条单文件 out-of-store 软链：`dotfiles/claude/statusline.sh` → `~/.claude/statusline.sh`（状态栏，**费用自己按 DeepSeek 价目算**，见第 8 节第 29 条）、`dotfiles/claude/cn-holidays.txt` → `~/.claude/cn-holidays.txt`（判峰谷用的法定节假日清单，数据文件）。claude-code 本体在 `apps.nix`；它的 `~/.claude/settings.json`（`statusLine.command`、bili 的托管块）是仓库外手工文件，**不归 HM 管**（见第 5 节表） |
| `cny.nix` | 一条软链：`dotfiles/cny/rate.sh` → `~/.local/bin/cny-rate`（claude 状态栏用的汇率，来源是 DeepSeek 双币价目表隐含的 USD→CNY，每天 09:00 后刷新一次，缓存落 `~/.cache/cny/`，兜底 6.75、可 `CNY_RATE` 覆盖）。pi 的 cny-cost 扩展（footer 额外挂 ¥）已移除 |
| `ai/deepseek-harness.nix` | 打包 `dsh` 命令（见第 7 节） |
| `ai/pi.nix` | `pkgsUnstable.pi-coding-agent`（26.11 只有 0.75.4，unstable 是 1.5.0；见第 8 节第 17 条）。只装本体：pi 的包 / 技能 / 扩展全走 `pi install`，落在仓库外 `~/.pi/agent/`（`settings.json` 的 `packages`），不入库 |
| `ai/billion-context.nix` | `buildNpmPackage` 打包 billion-context 0.1.213（上游只发预编译 dist，锁文件在同名子目录），产出 `bili` / `bili-proxy`；wrapper 只关自更新（`ACP_AUTO_UPDATE=0`），**不**在里面塞代理 —— 上游出口的代理写在仓库外配置文件里，见第 8 节第 31 条 |
| `ai/codex.nix` | `pkgsUnstable.codex` 覆盖到 0.179.0；`codex` 包装命令在 10800 监听时注入 HTTP(S) 代理及本机绕过变量，供 Codex 和它启动的子进程继承。凭证 `~/.codex/auth.json`、偏好 `~/.codex/config.toml` 都是仓库外运行态，不归 HM 管 |
| `ai/openwiki.nix` | `buildNpmPackage` 打包 openwiki 0.9.0（上游只发预编译 dist，锁文件在同名子目录 `ai/openwiki/`），产出 `openwiki` 命令。**唯一需要编译原生依赖的 npm 包**：`better-sqlite3@12.11.1` 被 `@langchain/langgraph-checkpoint-sqlite` 依赖，默认会去 GitHub 下 prebuild，所以设 `env.NPM_CONFIG_BUILD_FROM_SOURCE = "true"` 走源码编译（node headers 由 npm config hook 提供）。wrapper 把入口钉到 `dist/cli/cli.js` 并前插 node。**非 TTY 必须带 `--print`**，否则 Ink 报 `Raw mode is not supported`。升级 = 改 version + 重生成锁文件 + 重算 `npmDepsHash`（`nix run nixpkgs#prefetch-npm-deps -- package-lock.json`） |
| `ai/antigravity-cli.nix` | Google **Antigravity CLI**（命令名 `agy`，1.5.22）。和 IDE 是两个独立产品、版本线也不同（IDE 2.x / CLI 1.x）。nixpkgs 里没这个包：自己 pin 上游 flat 二进制（`manifests/linux_amd64.json` → GCS tar，105 MB，tar 内叫 `antigravity`），`autoPatchelfHook` 修 interpreter，安装后改名 `agy`。**不要跑官方 `agy install`**：它会往 `~/.zshrc` / `~/.profile` / `~/.bashrc` / `~/.zprofile` 写 PATH/alias，而这几个是 HM 管的 store 软链，写入必炸（PATH 已由 `home.packages` 提供）。**自更新已在 wrapper 里关掉**（`AGY_CLI_DISABLE_AUTO_UPDATE=1`，store 只读），升级 = 改 version + hash（用 `nix store prefetch-file` 算） |

## 5. dotfiles 的挂载方式（决定改完要不要 rebuild）

**动手前先查这张表**：

| 目标 | 方式 | 改完需要 rebuild？ |
| --- | --- | --- |
| `nvim`、`ghostty`、`foot`、`kitty`、`niri`、`yazi`、`umbriel`（整目录） | `mkOutOfStoreSymlink` 指向 `~/nix-config/dotfiles/...` | 否，保存即生效（foot 要重启 server 才读新配置，见第 8 节第 13 条；kitty 每个新窗口读一次、`ctrl+shift+f5` 重载；niri 会自己重载，umbriel 热重载） |
| `mpv/mpv.conf`、`mpv/input.conf`（单文件） | `mkOutOfStoreSymlink` 指向 `~/nix-config/dotfiles/mpv/*`：**不**整目录链，mpv 要往 `~/.config/mpv/watch_later/` 写播放进度 | 否，保存即生效 |
| `fontconfig/fonts.conf` | `xdg.configFile` 普通 source，落点 `~/.config/fontconfig/fonts.conf` | 是 |
| `noctalia/config.toml` | `programs.noctalia.settings` 指向仓库文件，构建期先 `noctalia config validate` 再软链 | 是 |
| `tmux` | 构建期 `builtins.readFile` 读进配置 | 是 |
| `starship.toml` | `mkOutOfStoreSymlink` 指向 `dotfiles/starship/starship.toml`：**必须可写**，noctalia 会写穿它；这个运行中的文件**不入库**（`.gitignore` 忽略），手写原始版跟踪在 `dotfiles/starship/starship.toml.orig` | 否，保存即生效（换壁纸会被 noctalia 注入调色板块，见下） |
| `claude/statusline.sh`、`claude/cn-holidays.txt`（单文件） | `mkOutOfStoreSymlink` 指向 `~/nix-config/dotfiles/claude/…`，落点 `~/.claude/statusline.sh` 与 `~/.claude/cn-holidays.txt`；**不**整目录链 `~/.claude`（里面有 projects/sessions/plugins 等运行态，且 `settings.json` 被 bili 写托管块） | 否，保存即生效（Claude Code 下一步刷新就重跑脚本）；节假日清单在**下一次状态栏刷新**时生效，但缺这个文件时脚本不会报错，只是节假日按工作日算 |
| `cny/rate.sh`（单文件） | 落到 `~/.local/bin/cny-rate`。汇率缓存在 `~/.cache/cny/`（仓库外） | 否，保存即生效 |
| `rime` | 自定义 activation 拷贝（见第 6 节） | 是 |
| `gh/config.yml` | **不在仓库里**：`xdg.configFile."gh/config.yml".enable = mkForce false`，由 gh 自己写 `~/.config/gh/config.yml`（仓库外、完全可写）。默认值不丢（`editor` 空 → 回退 `$EDITOR`=nvim） | 是（改的是 HM 开关），之后改 gh 配置只需 `gh config set` |

`mkOutOfStoreSymlink` 把**绝对路径**写死成 `${config.home.homeDirectory}/nix-config/dotfiles/...`，
所以仓库必须留在 `~/nix-config`；换目录要同步改 `modules/home/` 下的 `nvim.nix`、`ghostty.nix`、
`foot.nix`、`media.nix`、`niri.nix`、`yazi.nix`、`umbriel.nix`、`starship.nix`。

目录级 out-of-store 软链（`~/.config/<app>` 整体指向仓库目录）除了"改完不用 rebuild"，还有一个硬需求：
**noctalia 的主题模板要往这些目录里写文件**（niri 的 `noctalia.kdl` 与 `config.kdl` 里的 include 行、
foot 的 `themes/noctalia` 与 `foot.ini` 的 include 行、umbriel 的 `noctalia.toml`、ghostty 的
`themes/noctalia`）。指向只读 store 的软链会让这些写入直接失败（和 rime 是同一类坑，见第 6 节），
所以这几个目录一律软链到工作区 —— 生成的文件因此也落在仓库里（哪些该进版本库、哪些刻意忽略，
见下一小节）。

代价有两条，动手时留意：

- 程序自己往这些目录里写的东西会**直接出现在仓库里**。最典型的是 `ya pack` 装的
  `dotfiles/yazi/{flavors,plugins}`、noctalia 渲染的主题文件，`git status` 里会多出未跟踪/已修改文件，
  要不要提交由你决定（`.gitignore` 只挡敏感文件，不挡这些）。
- `~/.config/<app>` 这个路径本身是**符号链接**，不要以为在仓库外新建同名文件能覆盖它；
  改动一律落在 `dotfiles/` 里。

### 刻意不进版本库的：noctalia 模板渲染产物

noctalia 的主题模板会往上面这些 out-of-store 目录里**写**文件，换一次主题全部重写，
提交进去只是噪音，所以 `.gitignore` 按**具体路径**忽略它们：

| 模板 | 仓库内被写掉的路径 | 顺带还改什么 |
| --- | --- | --- |
| `niri` | `dotfiles/niri/noctalia.kdl` | 往 `config.kdl` 追加 `include "noctalia.kdl"` |
| `foot` | `dotfiles/foot/themes/noctalia` | 往 `foot.ini` 插 `include=…` 行 |
| `ghostty` | `dotfiles/ghostty/themes/noctalia` | 往 `config` 追加/改写 `theme = noctalia`（config 是手写 + 会被改写，照旧跟踪） |
| `umbriel` | `dotfiles/umbriel/noctalia.toml` | 重写 `config.toml` 的 `[include] files` 行 |
| `yazi`（**社区**模板） | `dotfiles/yazi/theme.toml`、`dotfiles/yazi/flavors/noctalia.yazi/` | `apply.sh` 会整份覆盖 `theme.toml` |

- **不要**写 `**/noctalia` / `**/noctalia.*` 这种宽规则：它会连带命中手写的 `dotfiles/noctalia/` 目录，
  而 noctalia 会把那个目录下所有 `*.toml` 合并加载 —— 被忽略就等于"改了配置不生效 / 提交时漏文件"。
- 代价：这些文件正是各配置里 include 的目标，所以**全新 clone（或 `git clean -xdf`）之后必须先跑一次
  noctalia 主题**，否则 niri / foot 报 include 缺失、umbriel 直接起不来、yazi 掉回默认主题。
- 只影响运行时渲染、不影响 flake 求值：flake 源码本来就不含未跟踪/被忽略的文件，而运行时读的是
  out-of-store 软链指向的工作区。
- **`dotfiles/starship/starship.toml` 也属于"被 noctalia 注入"的那一类**，但它走的是另一套办法：
  starship 没有 include 机制，模板只能把 `palette = "noctalia"` + 末尾一段带 marker 的调色板块
  **内联**进这个文件，每次换壁纸都会改一遍。所以运行中那份 `.gitignore` 忽略、**手写原始版**
  跟踪成 `dotfiles/starship/starship.toml.orig`；要改提示符配置就改 `.orig`。
  还原 / 新机器**不用手动**：`home.activation.starshipSeedConfig`（`modules/home/starship.nix`）会在
  运行中那份**缺失**时从 `.orig` 拷一份过去（只在缺失时动手，绝不覆盖 noctalia 注入的内容）；
  想把提示符重置回原始版再手动 `cp dotfiles/starship/starship.toml.orig dotfiles/starship/starship.toml`。
- **例外：`dotfiles/ghostty/config` 照旧跟踪、不忽略** —— noctalia 只往它里面改/加一行
  `theme = noctalia`，而它承载着字体、键位、shader 一大堆手写设置，所以换主题后变脏就正常 review 提交。

## 6. Rime 特例（不要"顺手优化"掉）

`modules/home/rime.nix` 刻意没用 `home.file`，而是在 `home.activation` 里 `install` 一份可写副本并删掉
`build/default.yaml`。原因（文件注释里有更完整的版本）：

- librime 用 **mtime** 判断配置是否需要重新部署，而 Nix store 文件 mtime 恒为 0 → 软链方案改了配置也不生效；
- Rime 会回写 `default.custom.yaml`，指向只读 store 的软链会报 `failed to save config to stream`；
- 现有写法是「内容真变了才拷贝 + 删 `build/default.yaml` 强制重新合并」，只重合并不重建词库，代价很小。

## 7. dsh（DeepSeek Harness）

`modules/home/ai/deepseek-harness.nix` 用 `writeShellApplication` 包装 `dsh`：

- 版本 **pin** 在 `@deepseek-ai/dsh@0.3.0-rc.2`（`npx --package=...`）。升级 = 改这一行 + rebuild +
  **检查并按需升级插件**（见下面陷阱 2）；
- runner 用 `node --expose-internals` 启动由 `$(command -v dsh)` 解析出的真实入口；
- 设置 `DSH_HOME = ${xdg.dataHome}/deepseek-harness`；
- 用户指令有两层：跨客户端默认值改 `~/.agents/AGENTS.md`；DSH 专用的团队工具和 `.docs/` 记录规则改 `dotfiles/dsh/agent-rules.md`。模块把 `$DSH_HOME/AGENTS.md` 链到仓库文件，`~/.dsh/AGENTS.md` 是其兼容入口；后续修改正文无需 rebuild。
- **node 由 fnm 提供，wrapper 不自己装 node**：`runtimeInputs` 里只有 `fnm`、`coreutils`、`pnpmOnly`、
  `gcc`、`python3`、`gnumake`；真正的 node 是 `fnm exec --using="$DSH_NODE_VERSION" -- …` 放进 PATH 的
  官方 node（默认 `DSH_NODE_VERSION=26`，现在解析到 fnm 的 v26.10.0）。`npx` 和 runner 里的 `node`
  都在**同一个** fnm 上下文里解析，所以不取决于调用者 PATH 上是什么 node —— 为什么非得是官方构建的
  node，见下面「两个版本陷阱」第 1 条；
- `gcc` / `python3` / `gnumake` 给 node-gyp 用：像 `dsh-better-sidebar` 依赖的 `node-pty` 这类包要在
  安装时现场编译原生模块（官方 node 不带头文件，node-gyp 会自己去 nodejs.org 拉）。它们只在 wrapper
  的 PATH 上，不进全局环境；
- `pnpmOnly` 是用 `symlinkJoin` 去掉 `pkgs.pnpm` 自带可执行文件（`node`/`npx`/`corepack`）、只留
  `bin/pnpm`、`bin/pnpx` 的包装，避免它按 PATH 顺序遮蔽 fnm 给出的 node（pnpm 在 dsh 进程里跑）——
  **不要**图省事直接写 `pnpm`。
- **`dsh web` 常驻走 systemd user 服务，不是前台手动起**：DSH 本身没有 daemon / service 模式，
  `systemd.user.services.dsh-web` 跑 `dsh-web` wrapper（`dsh web --no-open --port 3080`），
  `Restart = on-failure`、挂 `graphical-session.target`（机器开了 linger，挂 `default.target` 会在
  登录前启动、那时代理还没起来；niri / umbriel 两个会话都会拉起这个 target）。wrapper 在启动前最多等
  60s 让 `127.0.0.1:10800` 进入监听，再决定是否注入代理环境（等不到就直连）。启动 URL 带
  **每个进程一次性** token，用 `dsh-web-url` 从 `journalctl --user -u dsh-web.service` 取最新
  一条并 `xdg-open`（加 `--print` 只打印）。手动再起一个 `dsh web` 会端口冲突，先
  `systemctl --user stop dsh-web`；换进程后旧页面里的 cookie 失效，要重新用 `dsh-web-url` 打开。
- **代理只在启动时读一次**：交互式 zsh 的 `dsh()` 函数（`modules/home/shell.nix`，与 `pi()` /
  `opencode()` 同一套探测）在 10800 监听时注入 `http_proxy/https_proxy/all_proxy` 加大写变量和
  `NO_PROXY`，否则直连；服务侧由 `dsh-web` wrapper 自己做同样的探测。DSH 不读系统代理，改端口或
  开关代理后要新开一个 `dsh` / 重启 `dsh-web` 才生效（模型请求、`web_search`/`web_fetch`、MCP
  HTTP 以及它 bash 工具里起的程序都继承这份环境）。

### 两个版本陷阱（都踩过，别重复）

1. **node 必须是官方构建**。dsh 0.2.x 的宿主层（`dsh-app-boot` 的 `installRuntimeInterception`）调原生
   `node-addon-require-builtin`，它**反汇编运行中 node 的机器码**来定位 V8 getter 的偏移，所以只认官方
   发布的 node 二进制。nixpkgs 自己编的 node 会在宿主准备阶段直接硬失败（`nodejs-slim-24.19.0` 与
   `nodejs-26.8.2` 实测都一样）：

   ```
   dsh: host preparation failed: node-addon-require-builtin unsupported: Unsupported/no-getter
     (x64 sysv getter is not a recognized this->field accessor)
   ```

   所以 wrapper 用 `fnm exec` 取 node（默认 26，`DSH_NODE_VERSION` 可覆盖）：fnm 里没有该版本时会在进
   dsh 之前直接报错并提示 `fnm install 26`，不用等到宿主准备阶段看那段看不懂的 addon 报错。注意三点：
   `devtools.nix` 里的 `nodejs`（nixpkgs 24）跟 dsh 无关，别混；**把 `nodejs_26` 之类写进
   `runtimeInputs` 是无效的**（这么改过，rebuild 后照旧失败）；换 loader 版本也没用（把 0.2.0-rc.2 的
   `node-addon-require-builtin` 降到 0.1.6 仍报同一个错，说明 0.1.x 那个老 dsh 能跑纯粹是因为它没有
   这段宿主拦截）。顺带一提，`0.2.1-rc.5` / `0.2.2-rc.1` 这个 loader 都是 `^0.1.9`（rc.2 是 `^0.1.6`）——
   版本在动，但「只认官方 node」这个结论没变，wrapper 不用跟着改。
2. **插件必须跟 runtime 版本对齐**（插件装在仓库外，`git status` 里看不到）。dsh 启动时按
   peerDependencies 逐个检查 bundle，不匹配就整包 skip：

   ```
   dsh: skipping profile bundle "dsh-better-sidebar": Plugin dsh-better-sidebar@0.19.1 is incompatible
     with dsh 0.2.0-rc.2: peerDependencies {"@deepseek-ai/dsh-agent":"^0.1.5-rc.1", …}
   ```

   09-30 那次 `0.1.5-rc.1 → 0.2.0-rc.2` 的 bump 就是这样把 09-15 装的一批插件全废掉的（它们 peer 指
   `^0.1.5-rc.1`）。升/降 runtime 之后要检查插件兼容性。以下是与 `0.2.2-rc.5` 对齐的历史记录
   （2026-12-10 查证），**不代表兼容当前的 0.3.0-rc.2**：

   ```bash
   dsh plugin --profile web add \
     dsh-better-sidebar@0.33.0 @furongjun1999/dsh-memory@0.12.0 dsh-context@0.92.0 \
     dsh-dream-skin@11.29.0 dsh-rewind-plugin@0.26.0 dshmarket@1.87.1 \
     @linxin666/dsh-client-ui-skill-explorer@0.4.21 dsh-cost-meter@1.9.107
   # skill-explorer 0.4.22+ 的 peer 要求 dsh >= 0.2.3-alpha.4，0.2.2-rc.5 上最高只能用 0.4.21；
   # dsh-codex-connect 仍没有兼容 0.2.2-rc.5 的版本（peer 是逐版本白名单，见下）。
   # dsh-superpowers 走 git（github:icanfinish11/dsh_superpowers）、无 peer 约束，
   # 不参与版本对齐；要刷新上游 skills 才需要重新 add 一次（当前锁的提交 04265fc 已是最新）。
   ```

   （下面几条 `0.2.2-rc.1` 时代的兼容性分析仍是当时的记录，判断方法不变，具体版本号以本条为准。）

   **别照抄上面的版本号，也别直接写 `@latest`** —— 每次升 runtime 都要重新查证。判断依据是插件自己的
   `peerDependencies`，而不是它的版本号或发布时间：

   ```bash
   # 列出某个插件各版本对 dsh 子包的 peer 约束，挑一个覆盖你 runtime 的版本
   curl -s https://registry.npmjs.org/dsh-better-sidebar \
     | jq -r '.versions | to_entries[] | "\(.key)\t\(.value.peerDependencies["@deepseek-ai/dsh-agent"] // "-")"'
   # runtime 侧实际带的 cordis / schemastery（插件也 peer 这些）
   curl -s https://registry.npmjs.org/@deepseek-ai%2Fdsh/0.2.2-rc.1 \
     | jq '.dependencies | with_entries(select(.key|test("cordis|schemastery")))'
   ```

   几个具体结论，省得下次重推：

   - `0.2.2-rc.1` 带 `@deepseek-ai/cordis ~4.1.0`。`dsh-better-sidebar@0.30.x` 的 cordis 下限是
     `^4.0.5`（4.1.0 满足），peer 则全部指向 `^0.2.2-rc.1`；`0.28.x` 只到 `^0.2.1-rc.1`，
     在 0.2.2 上会被 skip。反过来 `0.2.1-rc.5` 只带 `~4.0.5`，所以 0.30 也装不上旧 runtime；
   - `dsh-codex-connect` 的 peer 是**逐个 runtime 版本枚举**的白名单（`… || 0.2.2-alpha.3`），
     不是范围。截至 2026-11 它的 `alpha` 标签（`0.2.0-alpha.12`）只枚举到 `0.2.2-alpha.3`，
     **没有**兼容 `0.2.2-rc.1` 的版本 —— 要保留它只能装 alpha.12 再手工在 `compatibility.json`
     里豁免 `{"dsh-codex-connect@0.2.0-alpha.12": ["0.2.2-rc.1"]}`，或者等上游跟进。
     它的 npm `latest` 标签长期落后（`0.2.0-alpha.10`），别写 `@latest`；
   - `@linxin666/dsh-client-ui-skill-explorer` peer 的是**元包** `@deepseek-ai/dsh`：
     `0.4.15` 起要求 `>=0.2.2-rc.1`（`0.4.14` 只要求 `>=0.2.1-rc.3`，对 0.2.2 也成立，但直接上 0.4.15）；
   - `react` / `react-dom` 那几条 peer 不参与判定（`dsh-context@0.53.2` 早就 peer `react ^18.3.1`
     且一直正常加载），别为它去动 profile 的依赖。

   - 手工开的逐版本豁免记在 `$DSH_HOME/profiles/<profile>/compatibility.json`
     （`{"<包>@<版本>": ["<runtime 版本>"]}`）：它会让那次不兼容被静默放过，升级到真正兼容的版本后
     应当把对应条目删掉（留 `{}` 也行）；
   - pnpm 11 还要求对安装期脚本逐个表决，写在 `$DSH_HOME/profiles/<profile>/pnpm-workspace.yaml` 的
     `allowBuilds` 里。占位文字 `set this to true or false` 会让 pnpm 以 exit 1 结束 → dsh 判定这次
     plugin 操作失败（**哪怕包其实已经装好了**）；`node-pty: true` 是必需的，其它第三方脚本先给
     `false` 更安全（官方包消费者本来也不跑它们的 `prepare`/`postinstall`）；
   - 同一个文件里的 `minimumReleaseAgeExclude` 是 pnpm 11 的「发布未满 N 分钟不许装」白名单，plugin
     manager 会把这次真正要装的 `<包>@<版本>` 追加进去。升插件后旧条目就成了死数据（留着无害），
     但如果报「发布时间太新」而列表里没有对应条目，就是这一步没写成；
   - 改了 bundles（增删插件）**必须重启**该 profile 的 dsh 进程才生效，`patchReload: live` 只管 patch
     文件。

**插件装在仓库外**：`dsh plugin` 装出来的插件落在 `$DSH_HOME/profiles/<profile>/`（`package.json` 的
`dsh.profile.bundles` + `node_modules`），不属于这份 flake，`git status` 里看不到。声明了
`dsh.bundle.patch` 的包会被自动追加成一层，没声明的只是普通依赖、要在 profile 的 `cordis.patch.yml`
里自己 insert 一行。`patchReload: live` 只热加载用户层 patch 文件，**改了 bundles 必须重启对应 profile
的进程**（如 `dsh web`）才生效。

### 多智能体默认值（web profile，2026-12-10 起）

写在 `$DSH_HOME/profiles/web/cordis.patch.yml`（仓库外，`git status` 看不到），三个 id-targeted 覆盖：

| 行 | 配置 | 作用 |
| --- | --- | --- |
| `agent-team` | `maxTasks: 256` + `defaultEnabled: true` | 新建**根**会话自动把 `team/mode` 存成开启：多出 `team_task_*` 四个共享任务板工具 + 团队分工系统提示。`team/mode` 已保存的会话以保存值为准（GUI 模型/推理菜单里「启用智能体团队协作」开关；手动关一次就是关）。子 agent 跟随根会话 |
| `subagent-spawn-in-process` | `providerName: spawn` + `agentRouteDefaults: {provider: openrouter, model: deepseek/deepseek-v4.1-flash-1017}` | 每个 `subagent` 子 agent 的静态路由基线。**为什么不用 `tool-subagent` 的 `agentOptions`**：后者优先级低于 GUI「子 agent 模型选择」授权的路由，一旦在 GUI 里启用授权就被它盖掉；`agentRouteDefaults` 先于工具参数、只被显式 `provider`/`model` 覆盖 |
| `agent-default-model` | `openrouter / deepseek/deepseek-v4.1-flash-1017` | 新会话（主会话）的默认模型，之前就在 |

取舍要点（都是实测/读源码得出的，别自己重推）：

- **fork 子 agent 拿不到这个默认值**：`subagent-fork-in-process` 刻意不暴露模型选择，继承父会话路由
  （为了和父共用 KV 前缀缓存）。要「所有子 agent 都换便宜模型」只能不用 `subagent_fork`。
- **团队协作没有「自动拉起子 agent」的机制**：`defaultEnabled` 只是把开关默认打开，子 agent 仍然要主模型
  自己调 `subagent`。想让主模型每轮都偏好派活，得靠提示词（下面「一个更彻底的做法」）。
- 上下游深度/并发是**运行态设置**：GUI → Plugins → Subagent → Limits（`Maximum recursion depth` 默认 1、
  `Subagent parallelism limit` 默认 8；后者是每个主 agent 下所有层级的子 agent 总数）。写在
  `$DSH_HOME/storages/` 里，不是这份 patch。
- 改完 **`systemctl --user restart dsh-web`**（或者 `dsh`）才生效；根的团队模式只对**之后新建**的会话生效。

一个更彻底的做法（本次**没做**）：上游没有「主模型自动拆分任务」的配置项，唯一的注入口是
`dsh-system-prompt` 的 `personaSuffix`（全局，所有 agent 都带这一类后缀）——但子 agent **同样**带这段
提示，不加「你是 lead/teammate」的区别它们会互相递归派活。要做的话得同时：① 用 preset 覆盖
（`- id: preset-standard` + 整段 `config.plugins` 重述）把派活规范放进 `dsh-agent-instructions` 读的
`AGENTS.md`；② 在 fork/spawn 场景里给子 agent 一个不同的 persona 排除这条。成本高，先不做。

## 8. 已知问题 / 陷阱

1. 仓库外的本地/密钥文件绝不入库：`~/.ai-api.zsh`（`shell.nix` source）、`~/.config/git/local.conf`（身份）、
   `dotfiles/nvim/lua/plugins/dbs_url/`（数据库明文）、`~/.config/nixos/extra-hosts`（DBeaver 遥测 +
   内网域名映射，eval 期用 `builtins.readFile` 读，所以求值命令要 `--impure`，见第 3 节）。
   `.gitignore` 已覆盖仓库内的这些，新增同类文件时同步补规则；`extra-hosts` 在仓库外，靠路径而不是 ignore 规则。
2. `modules/home/starship.nix` 的 `configPath` 必须和 `xdg.configFile."starship.toml"` 的落点**完全一致**：
   指到不存在的路径时 starship 会**静默**回退到内置默认配置（自定义 toml 被整个忽略，看着就像"配置没生效"）。
   现在两边都是 `~/.config/starship.toml`，而它是指向 `dotfiles/starship/starship.toml` 的 out-of-store
   软链（noctalia 的 starship 模板要写穿它），挪文件或改链要一起改。
   **注意那个目标文件不在版本库里**（它每次换壁纸都被 noctalia 注入，见第 5 节）：目标不存在时
   软链是悬空的，starship 会静默回退默认配置、**全程没有任何报错** —— 所以
   `home.activation.starshipSeedConfig` 在它缺失时会从 `.orig` 自动播种一份（只在缺失时动手，
   不会覆盖 noctalia 注入好的内容）。
3. 只有单 host / 单 user：新增主机要改 `flake.nix` 的 outputs，并考虑把 `username`、`system` 参数化。
4. 桌面启动项（`dotfiles/niri/startup.kdl`）里有 `ydotoold`、`polkit-gnome` 等，
   它们并不都由这份 flake 安装 —— 排查"命令找不到"时先确认是 Nix 装的还是手工装的
   （`GUI.for.SingBox` 由 `modules/home/apps.nix` 装；
   `foot --server` 里的 foot 由 `modules/home/foot.nix` 装，见第 13 条）。
   通知（`org.freedesktop.Notifications`）和剪贴板历史现在由 noctalia 接管，不要再装 mako/dunst/cliphist。
5. 截图**不依赖** grim / slurp（这两个包这份 flake 没装，`dotfiles/niri/keys.kdl` 里曾经
    `spawn-sh` 一个仓库里根本不存在的 `satty-screenshot.sh`，按下去只是静默失败）。截图入口是
    niri 26.04 内置动作（`screenshot` / `screenshot-screen` / `screenshot-window`，落盘路径由
    `config.kdl` 的 `screenshot-path` 决定，现在是 `~/Pictures/Screenshots/` 下带 `%Y-%m-%d %H-%M-%S`
    时间戳的文件）+ noctalia v5 的 `screenshot-region` / `screenshot-annotate` IPC。
    要改截图按键先看 `noctalia msg --help` 里有没有现成子命令，别再引入外部截图工具链。
   satty 现在**装了**（`modules/home/media.nix`，连带 `wl-clipboard`），但它只做「打开已有图片来画」：
   `Mod+Shift+A` → `dotfiles/niri/scripts/satty-last.sh` 打开截图目录里最新的一张。
   也就是说 satty 不参与截图、只是标注器，`noctalia msg annotate <path>` 是它的同类替代。
6. ghostty 现在取**上游 flake 的包**（`inputs.ghostty`，默认分支 `main`）：
   `modules/home/ghostty.nix` 的 `programs.ghostty.package = inputs.ghostty.packages.${…}.default`。
   历史上 2026-09 这么试过一次（当时锁的是 CI 分支 `tip`）并**因启动黑屏回滚**，2026-11-27 按要求
   再接一次；`tip` 分支现在已经不存在了（`git ls-remote --heads` 确认），所以只写 `github:ghostty-org/ghostty`。
   再出问题的最小回退 = 那一行改回 `pkgs.ghostty`（再把 `base.nix` 的 substituter / key 与 flake 输入清掉）。
   几个必须守住的点：
   - 上游 flake **不要**加 `inputs.nixpkgs.follows`（它自带 pin 的 nixpkgs-unstable 与 zig overlay，
     产物缓存也是按它自己那份构建的）；
   - 它的包不在 cache.nixos.org 上，得配 `https://ghostty.cachix.org`（key 见 `modules/nixos/base.nix`）
     才不用本地 zig build；上游 flake 的 `nixConfig` 作为 input 不生效，所以必须在本仓库再写一遍。
     那个 cache 确实可用（2026-09 实测命中的 nar.zst 约 25 MiB，直连可达）；
   - nixpkgs 的 `pkgs.ghostty-bin` 只支持 darwin（macOS `.dmg` 重打包），Linux 上没用；
   - `dotfiles/ghostty` 是**整目录** out-of-store 软链（见第 5 节），改配置本来就不用 rebuild —— 但别改回
     只链 `config` 单文件：config 里的相对路径是按 `~/.config/ghostty/` 解析的，单文件链时那里没有
     `shader/`，日志里会固定出现
     `warning(generic_renderer): error loading custom shaders err=error.FileNotFound`
     （`custom-shader = shader/cursor_warp.glsl` 实测就这样静默失效过），`themes/` 读到的也会是
     仓库外手工拷的那份。
   - `dotfiles/ghostty` 是**整目录** out-of-store 软链（见第 5 节），改配置本来就不用 rebuild —— 但别改回
     只链 `config` 单文件：config 里的相对路径是按 `~/.config/ghostty/` 解析的，单文件链时那里没有
     `shader/`，日志里会固定出现
     `warning(generic_renderer): error loading custom shaders err=error.FileNotFound`
     （`custom-shader = shader/cursor_warp.glsl` 实测就这样静默失效过），`themes/` 读到的也会是
     仓库外手工拷的那份。
7. 忽略 niri 的 `machine-custom.kdl` 报错：`config.kdl` 无条件 include 它，而这个文件不进版本库
   （`.git/info/exclude` 里挡着）。umbriel 的对应物 `machine-custom.toml` 是 `[include.optional]`，
   缺文件静默忽略、不报错 —— 两件事无关，别混。
8. `modules/nixos/greetd.nix` 没有用上游的 `services.displayManager.noctalia-greeter` 模块 —— 锁定的 nixpkgs 26.11
   里只有包（`pkgs.noctalia` / `pkgs.noctalia-greeter`）没有模块。两个硬约束：greeter 只读
   `/var/lib/noctalia-greeter/greeter.toml`（用 tmpfiles `L+` 软链进 store），且它靠 `XDG_DATA_DIRS`
   找 `*.desktop` 会话、会话包装脚本还要 `dbus-run-session`（greetd 服务自身环境里都没有），
   所以 greetd 的 command 指向一层包装脚本。AccountsService（用户列表/头像）与 polkit 也是它要的。
9. `dotfiles/nvim/` 有独立 `AGENTS.md`；nvim 目录是 out-of-store 软链，改 Lua **不需要** rebuild 但会被立刻读取。
10. imv **没**配默认打开方式：`~/.config/mimeapps.list` 是仓库外的手工文件（`image/png` 现在指向 Chrome），
    要改直接 `xdg-mime default imv.desktop image/png`。
11. 字体（`modules/nixos/fonts.nix` + `dotfiles/fontconfig/fonts.conf`）：
    - `fonts.conf` 里点名的 family **必须**在这份 flake 装的字体包里真的存在（改名字前先确认 `pkgs` 里有）。
      历史上这里写过 `Liga SFMono Nerd Font`（nixpkgs 没有，SF Mono 是 Apple 授权字体），family 解析不到时
      serif / sans-serif / monospace 会整体 fallback 到 DejaVu，等于整段配置白写。
    - 规则一律用 `qual="first"`（只看 pattern 里**第一个** family），中文组必须排在拉丁组**前面**，理由写在
      `fonts.conf` 顶部注释里：系统自带的 `49-sansserif.conf` 会给任何不含 generic 的请求末尾追加一个
      `binding="weak"` 的 `sans-serif`，用默认的 `qual="any"` 会把显式 family 请求（`Maple Mono NF CN` /
      `DejaVu Sans` / …）也判成中文/sans-serif，实测 `fc-match` 全部返回霞鹜文楷。
    - 请求带不带 `lang=zh` 取决于**进程的 locale**：niri 会话里由 systemd/D-Bus 拉起的进程是 `en_US`，
      只有 niri 自己 spawn 的子进程才继承 `environment {}`；umbriel 会把 `[environment] LANG=zh_CN.UTF-8`
      发布到 user manager 和 D-Bus，所以那边几乎全是 `zh` —— 同一份配置在两个会话里字体不一样是预期行为。
      排查时用 `tr '\0' '\n' < /proc/<pid>/environ | grep LANG` 看进程真实环境。
12. zen-browser 在 nixpkgs 26.11 里**不存在**，用 `inputs.zen-browser` 那个社区 flake：两个 follows 都要加
    （nixpkgs follows 是为了 autoPatchelfHook 链到版本匹配的系统库，home-manager follows 是为了它的
    mkFirefoxModule 语义跟本地 HM 一致）。装出来的命令是 `zen-beta`，不带包装的 `zen` 不要直接用。
13. foot 是整目录 out-of-store 软链（原因见第 5 节），因此**不能**再设 `programs.foot.settings`
    （HM 会想在 `foot/foot.ini` 落文件，和整目录软链冲突）。foot 只在启动时读一次配置，
    改完必须**重启 foot server** 才生效（`pkill foot` 后重登会话，或手动补一条 `foot --server`）；
    `SIGUSR1`/`SIGUSR2` 只切 `[colors-dark]`/`[colors-light]`，不是重载配置。
14. noctalia 走 `inputs.noctalia`（`github:noctalia-dev/noctalia/cachix`）拿 5.1.x 包 + `programs.noctalia` 模块：
    - **不要**给它加 `inputs.nixpkgs.follows`，也不要覆盖它的 nixpkgs —— 官方 Cachix 缓存按它自己的 nixpkgs
      构建，改了输入就等于放弃缓存（会本地编译 C++）。substituter 配在 `modules/nixos/base.nix` 的 `nix.settings`；
    - lock 在 `cachix` 分支（永远指向 CI 已缓存的提交），`main` 可能还没缓存；
    - `programs.noctalia.settings` 直接指向 `dotfiles/noctalia/config.toml`，`checkConfig = true` 会在**构建期**
      跑 `noctalia config validate`，键名写错直接 build 失败（这是好事）；
    - 运行时配置分两层：`~/.config/noctalia/*.toml`（仓库软链，只读）优先级低，
      `~/.local/state/noctalia/settings.toml`（GUI/IPC 写的）优先级高 —— 改了仓库配置不生效时先看/删后者；
    - **模板选择也在 state 层**：真正生效的是 `settings.toml` 的 `[theme.templates]`（现在
      `builtin_ids` 里含 niri / foot / ghostty / starship / umbriel 等 + `community_ids = [ "telegram", "yazi" ]`），仓库那份
      `dotfiles/noctalia/config.toml` 里的列表只是低优先级默认值。判断"某个模板会不会跑、会写哪些文件"，
      要去看 state 文件 + `~/.local/state/noctalia/community-templates/`；
    - 模板的渲染产物**不入库**（`.gitignore` 按路径忽略，清单见第 5 节），starship 的运行中配置
      （原始版另存 `dotfiles/starship/starship.toml.orig`）也在其中；唯一例外是 `dotfiles/ghostty/config`：
      它照旧跟踪，因为 noctalia 只往里面改/加一行 `theme = noctalia`，其余全是手写内容（见第 5 节）；
    - 系统 nixpkgs 26.11 里虽然有 `pkgs.noctalia`，但版本比上游 flake 旧、也没有模块，不要混用。
15. 代理前端：仓库里有三个壳，**当前常驻的只有 Clash Party**（`clash-party.nix`，见下面最后一条）；
    GUI.for.SingBox（`modules/home/apps.nix`）与 FlClash（`flclash.nix`，未 import）都只当备份。
    - **包必须取 unstable**：26.11 里 pin 的 1.23.2 上游已删 tag（`git/ref/tags/v1.23.2` → 404），
      `fetchFromGitHub` 永久失败，rebuild 会停在 "cannot download source from any mirror"；
      unstable 现在是 1.27.0，tag 还在；
    - 这个包只给壳，sing-box 内核由 GUI 运行时自己下载到 `~/.config/GUI.for.SingBox/`（上游给 Linux
      打了 XDG 路径补丁），所以第一次启动需要能连上 GitHub 拉内核；
    - 它不在 cache.nixos.org 上（`meta.hydraPlatforms = [ ]`），首次 rebuild 要本地编 pnpm 前端 +
      Go/wails，很慢（是编译，不是下载，别指望换镜像能加速）；
    - **当前不在启动项里**：`dotfiles/niri/startup.kdl` 那行已注释，常驻的是 Clash Party（见本条最后两段）；
    - 代理的 mixed-port 统一是 **10800**（HTTP / SOCKS5 共用）：`modules/home/shell.nix` 的
      `vpn` 别名、`modules/home/noctalia.nix` 的 `noctalia-proxy`、`dotfiles/niri/environment.kdl`
      里的注释都指它。改端口要一起改；
    - 它不开系统代理（非 GNOME 桌面也不该依赖 gsettings），所以需要外网的程序（nix 命令、noctalia、
      kubectl 等）各自显式指向 mixed-port。
    - `modules/home/clash-party.nix` 装的 **Clash Party** 是现在唯一常驻的那个：`startup.kdl` 里
      `spawn-at-startup "clash-party"`（可执行名其实是 `mihomo-party`，`clash-party` 是指向它的软链），
      另外两个壳的启动行都注释掉了 —— 别同时开两个（TUN 与路由规则会互抢）。它自带 Mihomo 内核，
      但上游 deb 的 `chrome-sandbox` 在打包时删了（不带 SUID），所以**只能**用 mixed-port / 系统代理；
      它的 mixed-port 默认 7890，必须在它自己界面里改成 **10800**（否则 `vpn` 别名 / noctalia-proxy /
      smartdns 的海外 DoH 就指着没人监听的端口了）；这个端口与订阅都是运行态设置（Electron 的
      userData 目录，不在仓库里），换机器要手动设。
    - `modules/home/flclash.nix` 里的 **FlClash**（同一个 clash-meta 系列的另一种图形壳，Flutter +
      GTK3、自带 FlClashCore 内核，自己 pin 上游 deb，见第 30 条）**已不再 import**，文件留着备查；
      它的 mixed-port 默认同样是 7890，要启用就得改成 10800。
16. 光标主题统一成 `Bibata-Modern-Ice`、尺寸 24，**四处字面量必须一致**：
    `modules/nixos/icons.nix`（装包，system 级是为了 greeter 用户也解析得到）、`modules/nixos/greetd.nix`
    （`greeter.toml` 的 `cursor.theme` / `cursor.size`）、`dotfiles/niri/environment.kdl` 的
    `XCURSOR_THEME` / `XCURSOR_SIZE` + `config.kdl` 的 `cursor { xcursor-size 24 }`、
    `dotfiles/umbriel/config.toml` 的 `[input.cursor].theme`/`size` 与 `[environment]` 里的同名变量。
    不设 `XCURSOR_THEME` 时 xcursor 会去找名为 `default` 的主题（本机没有），于是合成器自己画的
    边缘拖拽/移动光标、以及 Qt / XWayland / Electron 各自回退到内置箭头，看着就是"光标混用"。
    niri / umbriel 的 `[environment]`（niri 是 `environment {}`）**只在会话启动时生效**，改完要重开会话。
17. 单个包吃 unstable 的标准姿势（wechat、gui-for-singbox、pi 都走这套，见第 15、19 条）：
    - `flake.nix` 里有第二个 nixpkgs input `nixpkgs-unstable`（`nixos-unstable`），**不加** follows，
      只 `import` 成一个独立实例 `pkgsUnstable`，经 `specialArgs` 传给系统模块、经
      `home-manager.extraSpecialArgs` 传给用户模块（两边都要给）。
      **不要**把它接到 `nixpkgs.overlays`（会静默替换全仓库对该包的引用）、也不要顺着它把系统迁到 unstable；
    - `pkgsUnstable` 的 `config` 里只放行 `wechat` 一个 unfree 名字（它是闭源二进制），
      gui-for-singbox 是 `gpl3Only`、不涉及 unfree。别图省事写成 `allowUnfree = true`：那样这个实例就失去
      "新 unfree 包进来直接构建报错"的哨兵作用了；
    - 代价：store 里多一份 GTK/WebKit 闭包（挂 GC root，不会自动清）；gui-for-singbox 是
      Vue3 + Wails/WebKitGTK，不在 cache.nixos.org，首次 switch 可能本地编译；
    - unstable 的 pin 只在 `nix flake update`（不带参数）时移动，`nix flake update nixpkgs`
      不会碰它 —— 想控节奏就手动 `nix flake update nixpkgs-unstable`。
18. 系统里**唯一的 swap 是 zram，磁盘上没有 swap** —— 这是刻意的，不是当年装系统时漏配：
    - 证据：`hardware-configuration.nix` 的 `swapDevices = [ ]`、`/etc/fstab` 无 swap 行、
      `lsblk` 里没有任何 swap 分区，而 `swapon --show` 只有 `/dev/zram0`。**看到 `free` 里有 15Gi
      交换属预期现象，别当成配置泄漏、更别去"补上忘设的 swap"去动分区**；
    - 来源是 `modules/nixos/base.nix` 的 `zramSwap.enable = true`，生成
      `/etc/systemd/zram-generator.conf`（`zram-size = 50 / 100 * ram`、zstd、`swap-priority = 5`），
      30Gi 内存 → 15.3Gi 虚拟 swap。它**不预留内存**（空闲约 20KB 内核内存，实测压测 1.2G 峰值也只
      多占 ~10MB），真实容量受物理内存限制（zstd 对匿名页一般 2.5~3.5:1，全填满约吃 5Gi）——
      所以它是"吸收内存尖峰、推迟 OOM"的保险，**不是**额外内存。本地编译（umbriel / gui-for-singbox
      首次 switch 的 C++/Go/Wails）和 Chrome / Zen / Electron 的峰值正是靠它兜住；
    - `boot.kernel.sysctl."vm.swappiness" = 100`：zram 上压缩一页比丢一页 page cache 划算，
      默认的 60 会让内核倾向丢文件缓存而不去压冷匿名页，等于把 zram 闲置着；
    - **代价：不能休眠**（`/sys/power/state` 里有 `disk`，但 cmdline 无 `resume=`、也没有持久化
      swap 后端）。要休眠得在 btrfs root 上开 ~32Gi swapfile（必须 `chattr +C` 关 COW）或加分区；
      本机是双系统（350G NTFS + 600G btrfs root）没有空闲空间，而且
      `dotfiles/niri/scripts/swayidle.sh` 里连自动挂起都是注释掉的（用 `s2idle`），所以这个代价
      目前是 0 —— 想恢复休眠再评估，别为它拆分区；
    - 排查手法：`zramctl` / `cat /proc/swaps` 看用量，`cat /proc/pressure/memory` 看真实内存压力，
      `grep pswp /proc/vmstat` 看有没有真发生过换入换出（本机 1 天多 uptime 里是 0）。
19. 微信（`modules/home/wechat.nix`）：**包**取自 unstable，且必须带上 `QT_IM_MODULE=fcitx` 才能打中文。
    - 版本：26.11 = `wechat-4.1.1.4`、unstable = `4.1.1.8`。两个都是官方 Linux AppImage 经
      `appimageTools.wrapAppImage` 打成 bwrap FHS 沙箱（store 里那串 `-extracted` / `-fhsenv-rootfs` /
      `-bwrap`），所以 `base.nix` 的 `allowUnfreePredicate` 里**不再**需要 `"wechat"` ——
      unfree 放行跟着 `pkgsUnstable` 挪到 `flake.nix` 了（见第 17 条）；
    - 中文打不进去的根因**不是**沙箱、也不是缺 fcitx5-qt 动态库：这个 AppImage 里根本没有 Qt 动态库
      （`readelf -d opt/wechat/wechat` 里没有任何 `libQt*`），Qt 和 fcitx 的 platforminputcontext
      都是**静态**编进那个 135MB 主程序的（`strings` 里能查到 `QFcitxPlatformInputContextPlugin`，
      还有 `fcitx-qt5/qt5/platforminputcontext/fcitxinputcontextproxy.cpp` 的源码路径）。
      静态插件只在 `QT_IM_MODULE` 指到它时才会启用，而这个变量谁都没设 —— 会话里只有
      `dotfiles/niri/environment.kdl` 的 `XMODIFIERS=@im=fcitx`（走 XIM，实测对微信无效）；
    - 修法是**只给微信**套一层 `symlinkJoin` + `wrapProgram --set QT_IM_MODULE fcitx`（`fcitx` 不要写成
      `fcitx5`，fcitx5-qt 两个 key 都认，但社区踩坑记录全是 `fcitx`）。**不要**把它加进
      `environment {}` / `environment.sessionVariables`：fcitx5 是 `waylandFrontend = true`，
      全局设 `QT_IM_MODULE` / `GTK_IM_MODULE` 会让其它应用绕开 Wayland text-input 前端；
    - 这个 AppImage 的 Qt 只编了 xcb 平台插件（二进制里**没有** `QWayland*`），本来就跑在 XWayland 下，
      所以网上那种 `QT_QPA_PLATFORM=xcb` + 清空 `WAYLAND_DISPLAY` 的写法在这里是多余的；
    - **候选框变白（其它窗口是黑的）是同一个静态插件的另一面**：静态编进去的 fcitx5-qt 声明了
      `ClientSideInputPanel` 能力，候选框由**微信自己**画，而客户端侧主题要读
      `XDG_DATA_DIRS` 里的 `fcitx5/themes/<Theme>/theme.conf`。nixpkgs 的
      `environment.pathsToLink` 默认不含 `/share/fcitx5`，系统 profile 里根本没有那个目录，
      于是 `FcitxTheme` 找不到配置、退化成写死的白色兜底（`themeChanged()` 里
      `normalColor_=#000000` / `background_` 用 `#ffffff` 底 + `#a5a5a5` 高亮）——
      完全对上截图。服务端 classicui（GTK immodule 那条路）不受影响，因为 fcitx5 进程自己的
      `XDG_DATA_DIRS` 带着 `fcitx5-with-addons` 的 store 路径。修法是在 `modules/nixos/fcitx5.nix` 里加
      `environment.pathsToLink = [ "/share/fcitx5" ]`（**系统层，必须 rebuild**），
      别给微信 wrapper 塞 `XDG_DATA_DIRS`（会覆盖掉 bwrap 已经拼好的那一串 schemas 路径）。
      验证：`ls /run/current-system/sw/share/fcitx5/themes/` 有 `default` 与 `default-dark`；
      微信侧看 `/proc/<pid>/environ` 的 `XDG_DATA_DIRS` 里含 `/run/current-system/sw/share` 即可。
    - 排查手法：`tr '\0' '\n' < /proc/$(pgrep -f 'opt/wechat/wechat' | head -1)/environ | grep -E 'IM_MODULE|XMODIFIERS'`
      看沙箱进程真实环境；`strings <主程序> | grep PlatformInputContextPlugin` 看编进了哪些输入法插件；
      `strings -a -el <主程序> | grep fcitx5/themes` 能查到 `fcitx5/themes/%1/%2`，说明客户端侧主题
      查找逻辑确实在这份静态库里；fcitx5 侧用 `busctl --user list | grep -i fcitx` 确认
      `org.freedesktop.portal.Fcitx` 在。

20. mpvpaper（`modules/home/media.nix`）：拿 mpv 当视频壁纸，**只装包 + 一个手动开关**，不写启动项。
    - 包在 nixpkgs 26.11 里就有（`mpvpaper-1.8`，gpl3Only，不涉及 `allowUnfreePredicate`），自带一份 mpv；
    - 视频目录默认 `~/Videos/wallpapers`（`MPVPAPER_DIR` 覆盖），**刻意不放在 `~/Pictures/Wallpapers`**：
      那是 noctalia 壁纸面板的图片目录，混进视频会多出一堆打不开的条目。目录不存在 / 里面没有视频时
      脚本只弹一条通知就退出；输出默认 `ALL`（`MPVPAPER_OUTPUT=DP-1` 可只给一个屏）；
    - **为什么不放 `spawn-at-startup`**：mpvpaper 画在 layer-shell 的 `background` 层，noctalia 的静态
      壁纸也在那一层，两边同时画谁在上取决于层序 —— 属于"看运气"，所以它只当手动工具用
      （和 satty 一样：装了、有键位、不自动跑）；
    - 关掉靠 `pgrep -x mpvpaper` / `pkill -x mpvpaper`（`-f` 之后它自己 daemon 化、**没有** pidfile 可写），
      所以 `media.nix` 里顺带显式装了 `pkgs.procps`，别依赖系统闭包里碰巧有 pgrep；
    - 实际命令是 `mpvpaper -f -p -o "no-audio loop hwdec=auto" ALL <video>`。`-p` 只在"壁纸被全屏窗口
      盖住"时暂停（man 里自称是 hack，各合成器表现不一），更可靠的用法是 `~/.config/mpvpaper/pauselist`
      / `stoplist`（写程序名，用 `pidof` 匹配，比如 firefox/steam/obs）。另外别把选项记混：
      `-s` 是 auto-stop、`-n SECS` 才是幻灯片模式。

21. CachyOS 内核（`modules/nixos/kernel.nix`）：`linuxPackages-cachyos-latest-lto-zen4`（Clang + ThinLTO、
    按 Zen4 编；8945H 是 Zen4 / family 25，这一档真吃得到）。四个要点：
    - **`overlays.pinned` 只往 `pkgs` 里多塞一个 `cachyosKernels` 属性，不替换本仓库的 nixpkgs**
      （上游实现就是 `final: prev: { cachyosKernels = self.legacyPackages.…; }`，根本不理 `prev`），
      所以 home-manager 26.11 / noctalia / umbriel 的 pin 一个都不动，也不会全系统重编。**别换成
      `overlays.default`**：那个会拿我们的 nixpkgs 编内核，hash 与上游缓存对不上就得本地跑
      Clang+ThinLTO。同理**别加 `inputs.nixpkgs.follows`**（上游 README 明确要求，补丁是按特定内核
      版本准备的），并且用 `release` 分支而不是默认分支（前者永远指向 CI 已构建、缓存里有的提交）；
    - `boot.kernelParams = [ "amd_pstate=active" ]` 眼下是 **no-op**：6.18 的默认就是它（实测
      `/proc/cmdline` 里压根没这个参数，而 `amd_pstate/status` 已是 `active`、`scaling_driver` 是
      `amd-pstate-epp`）。留着是当保险 —— CachyOS 内核 config 自带 `CONFIG_AMD_PSTATE_DEFAULT_MODE`，
      换内核时默认值可能变。别顺手加 `passive` / `guided` / `amd_prefcore=disable` /
      `amd_dynamic_epp=enable`，也别上 SCX / BORE / BMQ / RT 和常驻 performance governor：
      这台机器是日常 + 开发，EPP 交给 `power-profiles-daemon` 切；
    - **缓存挂哪个 substituter 是决定性的，别想当然**：作者自己的 `attic.xuyh0120.win` 在本机
      **只有走代理的 10800 才连得上、直连不通**，而 `cache.xinux.uz`（上游 README 列的备用镜像）、
      `cache.nixos.org`、`noctalia.cachix.org` 都**直连可达**。为什么这要紧：`modules/home/shell.nix`
      里 `nr`/`nb`/`nu`/`nup` 的代理**只作用于客户端**（flake 输入抓取），而**下载 store 路径的是
      `nix-daemon`** —— 它由 systemd 拉起、不继承任何 shell 变量（`DefaultEnvironment` 为空、
      单元 `Environment=` 无 proxy、机器上没有 TUN）。挂 attic 就得每次内核升级 root + 代理手工
      `nix copy` 预取，漏一次就退化成几小时的本地 Clang+ThinLTO 编译（这个坑踩过一次）；挂直连
      可达的镜像则完全不用管。代价是镜像的 narinfo **重新签名**（整个文件只有 `cache.xinux.uz`
      一条 `Sig`），信的是镜像维护者而非上游 CI 作者，上游 README 也声明不保证它的安全与可用性。
      想换回 attic 只信一把 key，得先让 daemon 够得到它：开 TUN，或给 daemon 配代理（并把
      `cache.nixos.org` / cachix 放进 `no_proxy`，否则代理没起时连它们一起断）。
      排查手法：`nix eval --raw …kernel.drvPath` 取 hash，再分别**直连**和**走代理**测
      `curl -o /dev/null -w '%{http_code}' <substituter>/<hash>.narinfo`，就能看出这个缓存到底谁
      够得到。注意别用 `nix path-info --store <cache> <path> && echo ok` 在循环里判断 —— 它会误报
      **没缓存**（这里被它骗过一次），**以 curl 的 HTTP 码为准**。
      **首次激活还要手动预取一次**：`nixos-rebuild` 构建新系统用的是**当前**的 `/etc/nix/nix.conf`
      （还没有新 substituter），所以这一次的内核得在客户端侧先灌进 store（`nix copy` 的下载在客户端
      做，root 才受信那把 key）；激活之后 daemon 就认识它了，**以后升级内核不再需要任何手工步骤**。
      只取 `^out,modules` 而**不是** `^*`：`dev` 那个 output 有 **609 MiB**（out 25 + modules 156 MiB），
      而系统运行闭包里并不含它（实测当前系统的 `nix-store -qR /run/current-system` 里只有
      `linux-*` 与 `linux-*-modules`，没有 `-dev`）—— 写 `^*` 要多下 3 倍多：

      ```bash
      K=$(nix eval --raw --impure ~/nix-config#nixosConfigurations.nixos-adol.config.boot.kernelPackages.kernel.drvPath)
      sudo nix copy --from https://cache.xinux.uz \
        --extra-trusted-public-keys "cache.xinux.uz:BXCrtqejFjWzWEB9YuGB7X2MV4ttBur1N8BkwQRdH+0=" \
        "$K^out,modules"
      ```
    - `modules-shrunk` 那个 output **任何公共缓存里都不会有**（它依赖本机 `rootModules`，逐机不同），
      别看到它未命中就以为缓存坏了。它只是纯 shell 后处理（`modules-closure.sh`：按 rootModules
      挑模块 + 拷固件 + `depmod -a`），几分钟的活，**不是编译**；所以内核那几百 MB 下完之后，
      本地很快就会结束。
    - 升级内核 = `nu nix-cachyos-kernel`（内核版本从此不跟 nixpkgs 26.11 走，而是跟上上游 `release`
      分支）。注意 `nup` 那个脚本只做 `--update-input nixpkgs`，**带不走内核**。out-of-tree 模块
      （zfs / nvidia / virtualbox / vmware）不用自己想办法：上游 `packages.nix` 已经对所有
      `linuxPackages-*` 套了 `kernelModuleLLVMOverride`（LTO 内核编外部模块必需），连 vbox / vmware
      的 `makeFlags` 和 nvidia open 的补丁都补了；本机现在 `boot.extraModulePackages = [ ]`、
      `vmware.nix` 也没被 import，所以眼下无关。

22. 屏幕共享 / 飞书「共享屏幕」（`modules/nixos/niri.nix`）：**选择框弹出来了、选完却什么都没共享出去**，
    根因在合成器这侧的 PipeWire 格式集，不在飞书、也不在 portal 的偏好配置：
    - 证据在 niri 自己的日志（`journalctl --user -b | grep -iE "mutter_screen_cast|pw_utils"`）：
      `record_monitor` / `record_window` 都正常走到 `Connecting -> Paused` + `sending signal with <node id>`，
      紧接着 `Paused -> Error("no more input formats")` 和 `pw error id=2 seq=18 res=-32`。
      也就是说 portal 请求送到了 niri、流也建起来了、node id 也发给客户端了，是**格式协商**阶段判死的
      （`-32` = EPIPE；"no more input formats" 是 libpipewire 在客户端侧求 EnumFormat 交集为空时的报错，
      不是 daemon 崩了）。两种源都失败，所以跟飞书版本、跟"共享窗口还是整屏"都无关；
    - 为什么交集为空：niri 的 `org.gnome.Mutter.ScreenCast` 路径建出来的流**只有 DMA-BUF** 一种 memtype，
      EnumFormat 只给 `BGRx` + modifier `DRM_FORMAT_MOD_INVALID`（72057594037927935）；飞书内置的
      Chromium 交不出能匹配的格式。上游把它归给 pipewire 的 DMA-BUF 协商 bug
      （[niri#3145](https://github.com/niri-wm/niri/issues/3145) →
      [pipewire#5353](https://gitlab.freedesktop.org/pipewire/pipewire/-/work_items/5353)），
      并明确说"合成器提供 SHM 就能绕过"；
    - 修法：让 ScreenCast 走 `xdg-desktop-portal-wlr`（`xdg.portal.wlr.enable`）。它用 wlr-screencopy
      （niri 实现了 `zwlr_screencopy_manager_v1`，且支持 shm buffer），流里 DMA-BUF / SHM 都给，所以
      协商得成。接线只改**接口级**的偏好键
      `xdg.portal.config.niri."org.freedesktop.impl.portal.ScreenCast" = "wlr"`（按 `portals.conf(5)`，
      接口级的键优先于 `default`）。**不要**去 `mkForce xdg.portal.extraPortals`：它是列表合并，
      mkForce 会连带冲掉 umbriel 模块 `+=` 进来的 `xdg-desktop-portal-umbriel`（以及其它模块加的 portal）；也**不要**改
      `config.niri.default = [ "gnome" "gtk" ]`（nixpkgs 的 `programs.niri` 模块写死的，动它会影响
      Screenshot / FileChooser 等所有接口）。portal-gnome 照旧装着，照旧管 RemoteDesktop 等；
    - 代价一：**没有窗口共享了**。xdpw 的窗口捕获要 `ext-image-copy-capture-v1`，niri 26.04 没实现
      （`strings $(command -v niri) | grep ext_image_copy` 为空，只有 `zwlr_screencopy_*`），所以飞书里点
      「共享窗口」会退化成整屏。原来那条 Mutter 路径确实支持 `record_window`，但对飞书本来也是失败的，
      所以不算倒退。要窗口共享得等 niri 实现 ext-image-copy-capture；
    - 代价二：**选择器换成 wmenu**（`chooser_type = "dmenu"` + `chooser_cmd`）。xdpw 自己没有 GUI，
      不配 chooser 时（`chooser_type = "none"` 或 default 找不到 slurp/wmenu/wofi/rofi/bemenu/fuzzel）
      会**随便挑一个输出**，本机常热插 HDMI 外接屏，挑错了在会议里没法补救，所以宁可多按一次回车。
      `chooser_cmd` 用的是 wmenu 的 store 绝对路径（xdpw 是 user service，别指望 PATH）；
      144Hz 屏想省 CPU 可以在 `settings.screencast` 里加 `max_fps = "30"`；
    - 排查手法：改完先看 `cat /etc/xdg/xdg-desktop-portal/niri-portals.conf` 里 ScreenCast 那行是不是 `wlr`，
      再 `systemctl --user restart xdg-desktop-portal xdg-desktop-portal-wlr`（保险起见重开会话）。
      共享时 `busctl --user list | grep impl.portal.desktop` 应出现
      `org.freedesktop.impl.portal.desktop.wlr`，`journalctl --user -f | grep -i portal-wlr` 能看到
      screencast 起停，而 niri 侧不该再出现 `no more input formats`。
      注意 `xdg.portal.wlr.settings` 是**构建期**生成 ini 再用 `--config=` 传给 xdpw 的
      （nixpkgs `config/xdg/portals/wlr.nix` 覆写了 user service 的 ExecStart），所以
      `~/.config/xdg-desktop-portal-wlr/config` 和 `/etc/xdg/xdg-desktop-portal-wlr/` 都**不会**有文件，
      别去那儿找配置。

23. nvim 的 Java LSP（`dotfiles/nvim/lua/plugins/lang/java.lua`）：症状是打开 `.java` 弹
    `Client jdtls quit with exit code 1 and signal 0`。这个提示**极度误导** —— 它只说子进程退了，
    真正的原因埋在 `~/.local/state/nvim/lsp.log` 里的一行 stderr：
    `Error: Unable to access jarfile .../mason/share/jdtls/plugins/org.eclipse.equinox.launcher.jar`。
    2026-11 排查时是**四个 bug 叠在一起**，别只修一个：
    - **没人在装 jdtls**：`mason.log` 全文只出现过 `lemminx`（成功 1 次）和 `codelldb`（133 次全败），
      jdtls 零记录。因为 `java.lua` 只把它放进 `opts.servers`，而 `lsp.lua` 的
      `mason-lspconfig.setup({ ensure_installed = {} })` 是写死的空表；
    - **launcher jar 名写死且写错**：上游 `jdtls.py` 的 `find_equinox_launcher()` 是
      「先试无版本名的 `org.eclipse.equinox.launcher.jar`（注释写明那是 *mason-registry packaging*），
      再 glob `org.eclipse.equinox.launcher_*.jar`」。eclipse 官方 tarball（= nixpkgs 那份）里
      **只有带版本号的**，写死无版本名必然失败。glob 里那个**下划线是关键**：实测 tarball 里还有
      `org.eclipse.equinox.launcher.gtk.linux.{x86_64,aarch64}_*.jar` 和
      `org.eclipse.equinox.launcher.cocoa.macosx.x86_64_*.jar` 三个平台 fragment，
      写成 `org.eclipse.equinox.launcher*` 会把它们一起捞进来；
    - **`ensure_installed` 数组合并互相冲掉**（最隐蔽的一个）：`utils.extend_tbl` 底层是
      `vim.tbl_deep_extend("force")`，它对**数组是按下标覆盖而不是拼接**。7 个 lang 文件各写一份列表，
      实测合并结果只剩 `{ "lemminx", "codelldb" }`（index 1 被 `xml.lua` 抢走、index 2 被 `rust.lua`
      抢走），和 mason.log 完全对上 —— 所以「往 java.lua 的列表里加 jdtls」本身就是掷硬币。
      正确写法是仓库里已有的 `utils.list_insert_unique(opts.ensure_installed, {...})`
      （`vue.lua` / `markdown.lua` / `nushell.lua` 一直是对的）。修完实测 2 项 → **26 项**；
    - **`-configuration <dir>` 对只读 store 不安全**：equinox 会往配置区写 `.manager/.fileTable.lock`，
      而 nix 路线下那个目录在只读的 nix store 里。上游用的是 `-Dosgi.checkConfiguration=true` +
      `-Dosgi.sharedConfiguration.area=<dir>` + `…area.readOnly=true` +
      `-Dosgi.configuration.cascaded=true`，照抄。

    **jdtls 本体走 nixpkgs，不走 mason**（`devtools.nix` 的 `jdt-language-server` +
    `home.sessionVariables.JDTLS_HOME`；`java.lua` 按 `$JDTLS_HOME` → `$MASON/share/jdtls` 顺序探测，
    mason 只当兜底）。理由**不是速度** —— 实测两边都慢（eclipse.org 约 17KB/s，同一时刻
    cache.nixos.org 的一次 range 取样只有约 1.2KB/s）—— 而是**下载能不能活下来**：mason 在 nvim
    退出时会 abort 安装，51MB 基本不可能在一次会话里下完（codelldb 那 133 次
    "Installation was aborted" 就是这么攒的）；nix 归 nix-daemon 管，可续传、跨多次 `nr` 累积。
    已核实 cache.nixos.org **有**这个产物（narinfo HTTP 200、nar.zst 约 49MB），且它 References 里的
    openjdk-21.0.12.1 正是 `javaJdk` 在用的那个 store 路径，不会多下 JDK。
    包名坑：nixpkgs 里叫 **`jdt-language-server`**，`nix eval nixpkgs#jdtls` 会报
    "Did you mean one of gitls or natls?"。nixpkgs 那份的布局也和 mason 不同：
    `$out/share/java/jdtls/{plugins,features,config_linux}`，config 目录叫 **`config_linux`**
    （mason 可能改名成 `config`，所以两个都探），且**不含 lombok.jar**（上游 tarball 就不带，
    `java.lua` 对它有 `fs_stat` 守卫，缺了静默不带）。

    **mason 在本机的可用性边界**（决定哪些包别指望 mason）：直连 GitHub Releases **超时**
    （实测 25s 收 0 字节），所有 `pkg:github/...` 的包都装不上 —— `codelldb`、`java-debug-adapter`、
    `java-test`、`google-java-format`、`ruff` 都属此类；前三个已从 `ensure_installed` 摘掉，
    `google-java-format` 改由 nixpkgs 提供。`download.eclipse.org` / `projectlombok.org` /
    `registry.npmjs.org` / `pypi.org` / `proxy.golang.org` 可达，所以 jdtls 兜底、vtsls、
    basedpyright、debugpy、Go 那批工具是能装的。代理的混合端口是 **10800**（不是 7890），
    要救 GitHub 那些包得给 nvim 配 `https_proxy`。

    顺带两个同源坑：`mason-lspconfig.nvim` 已是 **v2**，`setup()` 只认 `ensure_installed` /
    `automatic_enable`，**不再读 `handlers`** —— 所以 `lsp.lua` 里那段 handler（连带各 lang 文件的
    `opts.servers` per-server 设置）一直是死代码；v2 的等价物是 `vim.lsp.config()` + `vim.lsp.enable()`。
    同时 v2 默认 `automatic_enable = true`，会对每个 mason 已装的包调 `vim.lsp.enable()`，
    所以必须 `automatic_enable = { exclude = { "jdtls" } }`，否则 mason 兜底装上 jdtls 后会和
    nvim-jdtls 抢着起两个 client。`rust.lua` 里那个 `codelldb_installed` 也是同类假阳性：
    `mason-registry.get_package()` 只查 registry 里**有没有这个包名**、不查装没装，
    而且 `local x = pcall(f)` 只接到 ok —— 两个错叠加，等于把空路径喂给 `get_codelldb_adapter()`。

    排查手法：`grep -o "Package(name=[a-z0-9_-]*)" ~/.local/state/nvim/mason.log | sort | uniq -c`
    一眼看出 mason 到底**尝试过**哪些包；再用 headless nvim 把合并后的 opts 打出来，
    就能抓到数组覆盖这类「静默丢配置」：

    ```bash
    nvim --headless -u ~/.config/nvim/init.lua -c 'lua vim.defer_fn(function()
      local o = require("lazy.core.plugin").values(
        require("lazy.core.config").spec.plugins["nvim-lspconfig"], "opts")
      print(vim.inspect(o.ensure_installed)); vim.cmd("qa!")
    end, 9000)'
    ```

    **修完之后又踩了两个坑，都是"路径明明存在却报没装"，一并记下来：**

    - **`vim.fn.expand("$MASON/…")` 是个陷阱**。mason.nvim 只在
      `mason-core/installer/InstallLocation.lua` 里设 `vim.env.MASON`，那是安装/卸载时才跑的代码，
      **正常启动一次根本不会设**。而 `expand` 对未设置的变量做的是**空前缀替换**：
      实测 `expand("$MASON/share/jdtls")` 返回 `"/share/jdtls"` —— 一个不存在、却长得像绝对路径的
      字符串，`fs_stat` / `glob` 静默失败。更阴的是 `expand("$NOPE")`（不带后续路径）反而返回
      字面量 `"$NOPE"`，两种行为不一致。另外 `vim.fn.glob("$MASON/…")` 是**双重错误** ——
      `glob` 根本不展开环境变量（java.lua 里 java-test 那行就一直这么写着，所以 DAP/单测的
      bundle 从来没被加载过）。正确做法是 `lua/util/init.lua` 的 `M.mason_root()`
      （mason.settings 的 `install_root_dir` → `vim.env.MASON` → `stdpath("data").."/mason"`，
      最后那个也是 `lang/vue.lua` 一直在用的写法），或者对具体包用
      `require("mason-registry").get_package(x):get_install_path()`。
      顺带：`get_package()` 只查 registry 里有没有这个**包名**、不查装没装，
      要判断装没装必须 `:is_installed()`；而 `local x = pcall(f)` 只接到 ok，
      里面 `return false` 也照样是真 —— `rust.lua` 的 `codelldb_installed` 两个错都占了。
      `rust.lua` 里 `share/lldb/lib/liblldb.so` 这个路径也是错的，mason 实际装在
      `packages/codelldb/extension/lldb/lib/liblldb.so`（`share/` 底下没有 lldb 目录），
      所以一律用 `get_install_path()` 拼、别猜布局。
    - **`{ a, b }` 里 a 为 nil 时 `ipairs` 会直接停**。`jdtls_home()` 原来写成
      `{ vim.env.JDTLS_HOME, jdtls_from_path(), mason_dir }` 再 `ipairs` 遍历 ——
      `JDTLS_HOME` 没设时第一项是 nil，表成了 `{ [1]=nil, [2]=… }`，
      而 **ipairs 遇到第一个 nil 就停**（实测这种表 ipairs 产出 **0** 项），
      后面两个候选压根不会被检查。`#t` 对带洞的表照样返回 3，所以也别指望用 `#` 判断。
      修法是显式跳过 nil 再收集。**注意 `JDTLS_HOME` 是 `home.sessionVariables`，
      `nr` 之后当前会话里仍然是空的**（要重开 shell / 重登桌面），所以这个洞必然被踩到；
      好在 `~/.nix-profile/bin` 是原地更新的软链农场，`exepath("jdtls")` 当场就能命中，
      顺着 realpath 走两层 dirname 就是 store 根 —— java.lua 就是靠这条兜住的，不必重启会话。

    **两条来源实测都通**（2026-11）：nix 那份走 glob 拿到
    `org.eclipse.equinox.launcher_1.7.100.v20251111-0406.jar`、config 目录是 `config_linux`、
    **没有 lombok.jar**；mason 那份（1.63.0，比 nixpkgs 的 1.58.0 新）走无版本名的 literal、
    config 目录叫 `config`、**带 lombok.jar**。所以**需要 lombok 注解支持就应该把 mason 排到前面**
    （改 `jdtls_home()` 里 `add()` 的顺序即可）—— 当初定"nix 优先"是因为 mason 下不动，
    后来 GitHub 可达了、mason 一次装齐 17 个包，这个前提已经变了。

    **`Client jdtls quit with exit code 13`（区别于 exit 1）**：exit 1 是 jarfile 找不到，
    exit 13 是 equinox 起不来，真正的线索同样只在 `lsp.log` 的 stderr 里：

    ```
    !MESSAGE Error reading configuration: /home/<user>/.eclipse/818858927_linux_gtk_x86_64/
             configuration/org.eclipse.osgi/.manager/.fileTableLock (Permission denied)
    ```

    两个独立成因，都要治：
    - **`-D…` 是 JVM 属性，必须排在 `-jar` 之前**。JVM 只解析 `-jar` 之前的选项，
      之后的一律当成传给 main 类的**应用参数**。用 `vim.list_extend(cmd, {…})` 把
      `-Dosgi.sharedConfiguration.area=` 之类追加到命令末尾 = equinox 压根没收到，
      于是退回默认配置区。判据：`.metadata/.log` 里的 `Command-line arguments:` 只剩
      `-data <workspace>`，说明那些 -D 全丢了。对照上游 `jdtls.py` 的 `exec_args`：
      所有 `-D…` / `-X…` / `--add-…` 都在 `["-jar", jar_path, "-data", …]` **之前**；
      而 `-configuration` / `-data` 是 **equinox 的程序参数**，在 `-jar` **之后**。
    - **别用 equinox 默认的 `~/.eclipse/<hash>/configuration` 当实例配置区**。那个 `<hash>`
      由 `sharedConfiguration.area` 算出来，所以 nixpkgs 的 `bin/jdtls` 包装脚本和
      nvim-jdtls 这条自定义 cmd 会算出**同一个 hash、抢同一个 `.fileTableLock`**；
      它还是跨项目共享的，残留锁 / 权限问题都会让 java 以 13 退出。
      修法是级联配置：`-Dosgi.configuration.cascaded=true` +
      `-Dosgi.sharedConfiguration.area=<只读的 nix config_linux>` +
      `…area.readOnly=true`（JVM 属性，`-jar` 前），再配一个**可写**的
      `-configuration <workspace_dir>-osgi`（equinox 参数，`-jar` 后）指向项目自己的目录。

    手工复现/验证很快，不用反复开 nvim（`124` = timeout = 进程活着在等 LSP 输入 = 成功，
    `13` = 失败）。要更硬的证据就直接喂一个 `initialize`：

    ```bash
    JH=$(dirname $(dirname $(readlink -f $(command -v jdtls))))/share/java/jdtls
    JAR=$(ls $JH/plugins/org.eclipse.equinox.launcher_*.jar | head -1)
    rm -rf /tmp/jp && mkdir -p /tmp/jp/data /tmp/jp/cfg && cd /tmp/jp
    timeout 40 java -Declipse.application=org.eclipse.jdt.ls.core.id1 \
      -Declipse.product=org.eclipse.jdt.ls.core.product \
      -Dosgi.checkConfiguration=true -Dosgi.sharedConfiguration.area=$JH/config_linux \
      -Dosgi.sharedConfiguration.area.readOnly=true -Dosgi.configuration.cascaded=true \
      --add-modules=ALL-SYSTEM -jar "$JAR" -configuration /tmp/jp/cfg -data /tmp/jp/data
    echo "EXIT=$?"
    ```

    按上面修完实测：进程活满超时（`EXIT=124`）、`~/.eclipse/` 不再新增条目、
    发真实 `initialize` 能拿到 `serverInfo = JDT Language Server (Standard) 1.58.0-SNAPSHOT`
    和 26 项 capabilities。

    顺带：`lsp.log` 里 `"rpc" "<java>" "stderr"` 一律记成 `[ERROR]`，那只是 nvim 把 stderr
    原样转成 ERROR 级日志，**不代表失败**（`WARNING: Using incubator modules: jdk.incubator.vector`、
    Spring 的 `BeanPostProcessorChecker` 警告都长这样）；`LSP[spring-boot] "Cannot find request
    with id N whilst attempting to cancel"` + `Unmatched cancel notification` 也是良性的
    取消竞态。判断 jdtls 死没死要看 `quit with exit code`，别被满屏 ERROR 带跑。
    另外 `spring-boot.nvim` 会**另起一个 java 进程**跑 vscode-spring-boot-tools，
    和 jdtls 同样用 `/etc/profiles/per-user/keith/bin/java`，所以在 lsp.log 里
    按进程路径根本分不清是谁 —— 只能看日志内容。

24. `pnpm_10` 被 nixpkgs 标成 **insecure**（一批 CVE），不放行会让整个 flake **求值失败**
    （`error: Package ‘pnpm-10.34.0’ is marked as insecure`），连带 `nix eval` / `nr` / `nb` 全跑不动。
    放行写在 `modules/nixos/base.nix` 的 `nixpkgs.config.permittedInsecurePackages`。
    为什么宁可放行也不升到默认的 pnpm 11：`iot-edge-ui` 的锁文件是 `lockfileVersion 9.0`，
    11 会把它重写成 10.0，在共享仓库里多一条无关 diff（详见 `devtools.nix` 注释）。
    **别用 `NIXPKGS_ALLOW_INSECURE=1` 环境变量糊过去**：只对单次调用生效，换个 shell 就又炸，
    而且 `nix-daemon` 根本不继承 shell 变量（同第 21 条那个坑）。
    撤销放行的两条路：等 nixpkgs 清掉 pnpm 10 的 `knownVulnerabilities`，
    或工程锁文件迁到 10.0 之后改用 pnpm 11 并删掉这一行。

25. mason 装的 `marksman`（Markdown LSP）起不来，报
    `Process terminated. Couldn't find a valid ICU package installed on the system`（退出码 134）。
    根因不在 nvim 配置：mason 那个包是 GitHub Releases 的 **.NET 自包含二进制**
    （`marksman-linux-x64`，单文件 .NET 9），启动时 `dlopen("libicuuc.so.<版本>")` 做全球化支持。
    NixOS 没有 `/usr/lib`，而 `programs.nix-ld` 的默认库集合（zlib/openssl/systemd/…）里**没有 icu**，
    所以它在 `System.Globalization.GlobalizationMode` 的静态构造里直接 `FailFast`；
    堆栈里的 `System.CommandLine` / `ResourceManager` 只是最先碰本地化的地方，别去查 F# 代码。
    修法：`modules/nixos/compat.nix` 的 `programs.nix-ld.libraries = [ pkgs.icu ]`。
    nix-ld 会把 `/run/current-system/sw/share/nix-ld/lib` 追加进 `LD_LIBRARY_PATH`，
    走 nix-ld 的预编译 ELF（含其它 .NET 工具）都能解析到；**改完必须 rebuild**（系统层）。
    手工验证不用等 rebuild：`LD_LIBRARY_PATH=$(nix eval --raw nixpkgs#icu)/lib marksman --version`
    能打出日期就说明只缺这一个库。
    **不要**改成 `DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1`：它会让所有 .NET 程序失去区域/排序
    支持，而且只在设了变量的进程里生效（`nix-daemon` 更是完全不继承 shell 变量，同第 21 条）。
    备选方案是换成 nixpkgs 的 `marksman`（`dotnetCorePackages` 打包，自己链好 icu，类似第 23 条
    jdtls 的做法），代价是要把 mason 那份从 `ensure_installed` 摘掉并保证 mason 的 `bin/` 不遮蔽它。

26. rust（`modules/home/devtools.nix`）走 **rustup**，不再是 `pkgs.rustc` / `pkgs.cargo`。
    - **不能并存**：`home.path` 是 `buildEnv`（没传 `ignoreCollisions`），`/etc/profiles/per-user/keith/bin`
      里的 rustc/cargo 会永远排在 `~/.cargo/bin` 前面，rustup 的 shim 等于没装；所以
      `home.packages` 里只有 `pkgs.rustup`，PATH 靠 `home.sessionPath = [ "$HOME/.cargo/bin" ]`
      （HM 的 sessionPath 是 prepend）前插；
    - **rust-analyzer / rustfmt / clippy 也走 component**，别从 nixpkgs 或 mason 装：`rustaceanvim`
      和 `conform` 都按 PATH 找，这样三者与 toolchain 严格对齐。改之前本机 `rust-analyzer`
      根本**哪儿都没有**（nix 没装、mason 的 `packages/` 里也没有），`lang/rust.lua` 的
      `vim.lsp.enable("rust-analyzer")` 一直是空转。codelldb 仍旧不可用（GitHub Releases 不通，见第 23 条）；
    - **首次激活后要手工初始化一次**（在仓库外，`git status` 看不到）：
      `rustup-init -y --no-modify-path && rustup default stable && rustup component add rust-analyzer rustfmt clippy`。
      `--no-modify-path` 别省：PATH 已由 `sessionPath` 管，让 rustup 改 zshrc 会重复；
    - 官方 toolchain 是动态链接的预编译 ELF（解释器 `/lib64/ld-linux-x86-64.so.2`），能跑靠
      `modules/nixos/compat.nix` 的 `programs.nix-ld`（见第 25 条），链接器 `cc`/`gcc`/`ld` 由
      `nvim.nix` 装的 gcc 提供；
    - **代价**：rust 版本从此不跟 `flake.lock` 走（由 `rustup default` / 项目 `rust-toolchain.toml`
      决定，换机器要重跑上面那行）；`~/.rustup` 不受 nix GC 管，一个带 RA + src 的 toolchain 约
      1–1.5 GB，多装几个要自己 `rustup toolchain uninstall`；工程 `nix develop` 自带的 rustc 与
      shim 谁生效取决于 PATH 顺序（direnv 前插，通常 devShell 赢）—— 冲突时先 `which rustc`。

27. npm 全局包（目前只有 qmd）走**用户级 prefix**，不进 nix store：本机 `npm prefix -g` 指向
    `nodejs-slim` 的 store 路径（只读），`npm i -g` 必失败。`~/.npmrc` 里 `prefix=~/.local/share/npm-global`
    （仓库外，新机器要自己设），PATH 由 `modules/home/shell.nix` 的
    `home.sessionPath = [ "$HOME/.local/share/npm-global/bin" ]` 前插（同第 26 条 rustup 的写法）。
    - **qmd 是 pi-memory 的搜索后端**（`memory_search` 没有它就报 `qmd available: ✗`；`memory_write` /
      `memory_read` / `memory_forget` 不依赖它）。nixpkgs 里**没有**（`nix eval nixpkgs#qmd` 报
      "Did you mean one of dmd, pmd, qmk"），只能 npm 装：
      `nix shell nixpkgs#python3 --command npm install -g --allow-scripts=node-llama-cpp,tree-sitter-go,tree-sitter-python,tree-sitter-rust,tree-sitter-typescript,tree-sitter-javascript @tobilu/qmd`；
    - 三个必踩的坑：① npm 11 **默认不跑 install script**，漏掉 `--allow-scripts=…` 那串会装出一个
      "能跑 `qmd --version` 但没有 llama 绑定" 的空壳（6 个包：node-llama-cpp 的后处理下载 llama.cpp
      预编译，加 5 个 tree-sitter 的 node-gyp-build）；② 本机全局 PATH 里**没有 python3**（node-gyp 要用），
      所以套一层 `nix shell nixpkgs#python3`；③ 首次 `qmd embed` 要从 GitHub 下
      `embeddinggemma-300M-Q8_0.gguf` + llama.cpp，**得给命令加 10800 代理**（同第 21 条：别指望 daemon）。
    - 装完体积：包约 854 MB + `~/.cache/qmd` 约 322 MB（模型），都不受 nix GC 管；
    - 设备：`qmd doctor` 报 **no GPU acceleration**，纯 CPU（8 核）。想快可上 Vulkan（`vulkan-loader`
      进 PATH），或设 `QMD_FORCE_CPU=1` 把 CPU 模式显式化；实测单个 chunk 从冷启到 embed 约 1 分 12 秒
      （大头是模型加载，不是编码）。

    **`__HM_SESS_VARS_SOURCED` 陷阱（PATH / 环境变量类改动都会撞上，不只 qmd）**：
    `/etc/profiles/per-user/keith/etc/profile.d/hm-session-vars.sh` 开头有守卫
    `if [ -n "${__HM_SESS_VARS_SOURCED-}" ]; then return 0; fi`，紧接着它**自己 export 这个变量** ——
    于是一旦某次激活后的会话把它带出去了，后续所有子进程都继承它，新 shell 跑到守卫处直接 `return 0`，
    `sessionPath` / `sessionVariables` 整段不再执行。表现就是「改了 `shell.nix`、`nr` 也跑了，新终端还是找不到
    命令」，而且生成物里明明有那一行。
    - 判据：`grep -n '<你加的名字>' /etc/profiles/per-user/keith/etc/profile.d/hm-session-vars.sh`（有）+
      `env -u __HM_SESS_VARS_SOURCED zsh -lc 'command -v <命令>'`（能命中）= 就是守卫问题，不是配置写错；
    - 就地修复：`unset __HM_SESS_VARS_SOURCED && exec zsh -l`；彻底解决 = 开新终端；
    - **从旧会话拉起的 GUI 程序（终端模拟器、pi 本身）也继承了这个变量**，所以改完这类配置必须
      **从新终端重开**那个程序，只 `nr` 一下不算数。
    - 2026-11-12 实测的泄漏源头是**合成器本身**：`/proc/$(pgrep -x niri)/environ` 里就有
      `__HM_SESS_VARS_SOURCED=1`（那次 niri 是 11-09 从终端手工 `niri --session` / systemd user
      起的，不是 greetd 起的）。合成器带上了这个变量，之后所有终端及其子进程都带 → 开新终端也没用，
      只能整段会话重启（登出再登录，走 greetd 起的 niri 环境是干净的）；
    - `modules/home/shell.nix` 已加自愈（`programs.zsh.envExtra` → `~/.zshenv`）：检测到
      「守卫变量在、而 `EDITOR` 为空」就 `unset` 守卫并重跑一遍 hm-session-vars.sh，所以升级到
      当前配置之后即使被泄漏污染也能自动恢复；判据仍以上面那条 `env -u …` 为准。

28. 蓝牙（`modules/nixos/bluetooth.nix`）在本机是 **MT7922 组合卡**：Wi-Fi 走 `mt7921e`（PCIe），
    蓝牙是同一模块上的 **USB 功能**（`0489:e0f5 "Wireless_Device"`，`btusb` + `btmtk`，BlueZ 5.86）。
    所以「卡顿 / 掉连 / 重连慢」几乎都不是 BlueZ 的锅，而是下面几条：
    - **USB 运行时挂起是头号元凶**：该 USB 设备默认 `power/control=auto`、autosuspend 延迟 2s，
      `btusb` 的 `enable_autosuspend` 默认也是 `Y`。空闲两秒功能就被挂起，第一个包要先 resume
      （延迟尖峰）；resume 失败就是 `hci0` 消失 / `command tx timeout`，只能
      `systemctl restart bluetooth` 救。修法两处一起上：
      `boot.extraModprobeConfig`（模块级）+ udev 把 `power/control` 钉成 `on`（设备级）。
      判据：`cat /sys/module/btusb/parameters/enable_autosuspend` 应为 `N`，
      `cat /sys/bus/usb/devices/1-4/power/control` 应为 `on`。
    - **重连间隔默认涨到 64 秒**：`[Policy] ReconnectAttempts=7` + `ReconnectIntervals=1,2,4,8,16,32,64`，
      断链后越往后等得越久。现改成 15 次、`1,2,4,8,16` 封顶，最坏 16 秒内再试。
    - **键鼠走的是 `input.conf` 不是 `main.conf`**：`UserspaceHID`（默认 true，走 uhid，重连由
      bluetoothd 统一管）和 `IdleTimeout`（必须 0，正整数会让键鼠空闲被断开再重连）都写在那儿。
    - `FastConnectable=true` 直接改善「按一下键/唤醒主机到连上」的体感，代价是适配器待机功耗略升；
      笔记本上愿意换功耗可以关掉，其余几条不要动。
    - **2.4G Wi-Fi 共存**：MT7922 的 Wi-Fi 与蓝牙共用天线，连 2.4G AP（本机 `scet` 是 2447MHz）时
      键鼠延迟和丢包会明显变差，能连 5G（`scet_5G`，5200MHz）就连 5G；这不是配置能修的。
    - 音频设备（耳机）另有链路：编解码器和 `bluez5.*` 在 **WirePlumber** 配置里，不在本模块；
      出问题先看 `wpctl status` / `journalctl --user -u wireplumber`，别在这儿加 BlueZ 实验开关。
    - 注意 `main.conf` 的键名写错**不会报错**，bluetoothd 直接忽略。加键前对照 BlueZ 源码
      `src/main.conf`（`/etc/bluetooth/main.conf` 只是 nixpkgs 用 `formats.ini` 生成的两行起底）。

29. claude 跑 DeepSeek 后端时**它自己算的费用是错的**（`dotfiles/claude/statusline.sh` 因此自己算）：
    - 根因：claude-code bundle 里是硬编码的 6 个 Anthropic `pricing_tiers`，**没有任何自定义价目
      的设置项**（`customPricing` / `modelPricing` / `pricingOverrides` 全为 0），所以 `deepseek-*`
      这种未知模型统一落到 `tier_5_25`（$5/M in、$25/M out、$0.5/M cache read）；它自己的 `/cost`
      也会追一句 `(costs may be inaccurate due to usage of unknown models)`。
    - 虚高幅度实测：一次 21,551 in + 2 out 的请求报 $0.107805（= 21551×5 + 2×25，正好 tier_5_25），
      而 DeepSeek 实价 $0.00647 峰 / $0.00324 谷 → **17~33 倍**；缓存读那一项 claude 记 $0.5/M、
      DeepSeek 记 $0.003~0.006/M，差约 100 倍，而它恰恰是占大头的一项。
    - 所以状态栏不再用 `.cost.total_cost_usd`：读 stdin 的 `.transcript_path`，按 `message.id`
      去重累加 usage，**逐条按消息自己的 UTC 时间戳**判峰谷，再乘 `~/.local/bin/cny-rate`。
      价目表（USD/1M，2026-11 官方）：flash `0.15/0.30` miss、`0.003/0.006` hit、`0.6/1.2` out；
      pro `0.66/1.32`、`0.022/0.044`、`1.98/3.96`（均是 **谷/峰**）。峰时 = 周一至周五
      `01:00-04:00`、`06:00-10:00` **UTC**（= 北京时间 09:00-12:00、14:00-18:00）。
    - **中国法定节假日按谷时**（用户明确要求）：清单在 `dotfiles/claude/cn-holidays.txt`，软链到
      `~/.claude/cn-holidays.txt`。只列「放假日期」，调休补班不用管（补班落在周末，本来就按谷时）。
      数据来自 `github:NateScarlet/holiday-cn`（对应 gov.cn 通知），每年 11 月补次年；缺失年份
      不报错，那天按普通工作日算（偏保守）。
    - 兜底：transcript 不可读 / 超过 20MB / 出现表里没有的模型（且真有 token 消耗）时，回落到
      claude 给的 `total_cost_usd`（就是那个虚高的数）。`<synthetic>` 这类零消耗行不算未知模型。

30. FlClash（`modules/home/flclash.nix`，**当前未 import**，留着备查）：**不要以为它能在应用里自更新，也别指望 nixpkgs 跟版本**。
    - 版本三条线的现状：26.11 的 `pkgs.flclash` 停在 **0.8.92**（这套代码 26.11 期间不会有新版本）；
      `pkgsUnstable.flclash` **根本不存在** —— nixpkgs 已把这个包删除，报
      `error: 'flclash' has been removed due to low number of users and lack of maintenance.`；
      上游最新稳定版是 **0.9.5**（`0.9.5-pre.*` / `0.9.5-rs.*` 是预览 tag，其中 `-rs` 是另一条 Rust
      重写的线，别跟；0.9.4 的 deb 还叫 `FlClash-dev-<ver>-…`，0.9.5 改回 `FlClash-<ver>-…`）。所以只能自己 pin 上游 `.deb`，版本/hash 写在模块里，升版本 = 改两行 + `nr`。
    - **自更新在这里必然失败**：界面的「检查更新」会下载新包并替换自身，而 `$out` 在 store 里只读、
      也没法声明式换成另一个 store 路径。同理它写 `/etc/systemd/system/flclash-helper.service` 的
      **TUN 模式也装不起来**（NixOS 的 `/etc` 只读），界面上表现为
      `failed to launch elevated helper installation`。它现在是 `startup.kdl` 里唯一的代理前端，但**只按
      mixed-port 模式用**（mixed-port 要设成 10800，见第 15 条）；要 TUN 得另写一个 NixOS 服务把
      `FlClashHelperService` 声明式跑起来。
    - 打包姿势（和 `dbx.nix` / `sqlkit.nix` 一致，但多两个 Flutter 特有的点）：
      ① 保持 **`/opt/FlClash` 这套 bundle 布局**（`FlClash` + `FlClashCore` + `FlClashHelperService`
      + `lib/` + `data/`）—— Flutter embedder 按 exe 所在目录找 `lib/` 和 `data/`，搬到 `$out/lib` 就起不来；
      ② 上游自己的 RUNPATH 是 `$ORIGIN/lib`，而 `autoPatchelfHook` 默认会用 store 路径**覆盖**它，
      插件就找不到同目录的 `libflutter_linux_gtk.so`，所以必须 `appendRunpaths = [ "$ORIGIN" "$ORIGIN/lib" ]`，
      并用 `preFixup` 里的 `addAutoPatchelfSearchPath $out/opt/FlClash/lib` 把 bundle 自带的 lib 加进搜索路径；
      ③ `autoPatchelfIgnoreMissingDeps = [ "libjvm.so" ]` 是必要的：`libdartjni.so`（flutter 的 `jni` 插件，
      只给 Android 用，Linux 上没有任何 ELF 的 NEEDED 指向它）NEEDED 了 `libjvm.so`，为它拖一整个 JDK
      进闭包不值得。
    - `$out/bin/FlClash` 只是 wrapper（真身在 `$out/opt/FlClash/FlClash`）：别把两者写成同一路径，
      否则 bash wrapper 覆盖 ELF 后 exec 自己、无限自举（dbx.nix 里踩过）。desktop 文件用 deb 自带的
      （`Exec=FlClash %U`、`StartupWMClass=com.follow.clash`），图标只有 128 / 256 两档。
    - `libsecret` 不在 NEEDED 里但必须给：`flutter_secure_storage` 是 dlopen 用的（存订阅 / 口令），
      缺了会在保存凭据时报错，不是启动就崩。

31. billion-context（`modules/home/ai/billion-context.nix`）的**上游出口默认是 direct**，这点和别的程序不一样：
    - 症状：pi / claude 里报 `502 "acp-proxy failure: upstream-timeout ETIMEDOUT api.openai.com"`（或 api.anthropic.com），
      而同一台机器的 `curl` 走 10800 明明通 —— **不是网络问题**；
    - 根因：上游刻意把 `upstreamProxyMode` 默认成 `direct`（#346/#357），而解析顺序里
      `proxy = BILI_UPSTREAM_PROXY ?? (direct ? "" : …)`：mode 是 direct 时**顶层 `proxy` 和
      `HTTPS_PROXY`/`HTTP_PROXY`/`ALL_PROXY` 全都不读**。所以「进程里明明有代理变量」不等于 bili 会用；
    - 还有个容易误判的点：launcher 派生 daemon 时 `stripInheritedProxy` 会把标准代理变量**剥掉**
      （只留 `BILI_INHERITED_*` 一份快照），所以 `export HTTPS_PROXY` 再 `bili` 也带不进去；
    - **本仓库的口径：代理写在仓库外配置文件，不进 flake**。`~/.config/billion-context/billion-context.json` 里
      加一行 `"upstreamProxy": "http://127.0.0.1:10800"` 即可 —— 有它时 mode 自动算成 `manual`，
      `bili` 派生的 launcher / daemon 与 pi 的**进程内**引擎（`BILLION_CONTEXT_PROXY=http://billion-context.inline`，
      不起独立端口，读同一份 fileConfig）都吃这一条，所以不用给 `bili` 或 `pi` 套 wrapper；
      代价是这台机器的该文件不进版本库，换机器要自己补（同第 1 条的其它仓库外文件）；
    - 等价写法备份：命令行 `bili -F http://127.0.0.1:10800 <client>`（`-F` 必须写在 client 名**之前**，留给临时排查），
      或 env `BILI_UPSTREAM_PROXY` / `BILI_UPSTREAM_PROXY_MODE=auto`（后者让 direct 改成回落到标准代理变量）；
      优先级 env > Web UI manual > 顶层 `proxy`，所以临时想换出口用 env 覆盖就行；
    - 细节：必须是 `http://`（SOCKS5 会被拒，clash 的 mixed-port 本身就吃 http）；指回 bili 自己端口会被
      当成环路忽略；空字符串 = 显式 direct。配置在**启动时**读，改完要重开那次 launch（`bili pi` 每次起新实例，
      不用管其它已经跑着的 daemon）。

32. ToDesk（`modules/nixos/todesk.nix`）：**自己 pin 5.2.3.0**（nixpkgs 只有 4.7.2.0）。
    - 为什么升 5.x：4.7.2.0 的被控端只抓 X11，本机 niri/Wayland 被控进来是黑屏；5.2.3.0
      （2026-11-12）才加 Wayland 桌面支持，现在控制/被控都能用。
    - 包：deb 解包 + `buildFHSEnv`。`/opt/todesk/bin` 必须留在原位被 bwrap 绑进去
      （三个主程序 RPATH 是 `$ORIGIN`，按 exe 同目录找 `libzrtc.so`）；托盘图标用 nixpkgs 的
      `libayatana-appindicator` 补 `libappindicator3.so.1`（deb 不带）；desktop 项自己写
      （deb 那份强制 `LIBVA_DRIVER_NAME=iHD`，本机 AMD 8945H 是 radeonsi，硬解会直接失败）。
    - **`GDK_BACKEND=x11` 必须设**：GTK3 来自 FHS 里的 nixpkgs（带 Wayland 后端），GUI 只编了
      xcb 平台插件，不指定会按 `WAYLAND_DISPLAY` 选 Wayland、窗口出来但输入没反应。指定后
      经 xwayland-satellite 显示，`niri msg windows` 里应见 `App ID: "ToDesk"`。
      `GDK_SCALE=2`：4.x/5.x 都不认 niri 的 scale 1.6（本机 2880x1800 / 逻辑 1800x1125），
      按 1:1 物理像素画会偏小；GTK3 没有小数缩放，只能整数 2（相对其它窗口 1.25 倍）。
      `LD_LIBRARY_PATH=/opt/todesk/bin`：`libzrtc.so` 连 RUNPATH 都没有，缺了报
      `libzulerLog.so: cannot open shared object file`。
    - **service 秒退（约 80ms、journal 只剩 `Deactivated successfully`、exit 0）的四个坑**：
      1. `/var/log/todesk/` 的 xlog 和 `cache/*.mmap3`；`ProtectSystem=strict` 下 `/var` 只读。
         用 `ReadWritePaths = [ "/var/log" ]`（4.x 还写 `/var/log/todesk_master`、
         `todesk_slave` 两个**文件**，别用 `LogsDirectory`，它会建成目录）。
      2. `/tmp/todeskipc`：5.x 服务端 `initIpc` 建的文件套接字（0777）；strict 下 `/tmp` 也
         只读，bind 失败同样静默 exit 0 → `ReadWritePaths` 补 `/tmp`。
      3. GUI↔service 的 IPC 要能看到这个套接字 → `PrivateTmp = lib.mkForce false`（默认
         true 会把它困在 service 私有 /tmp 里，表现就是「窗口能开、键鼠完全没反应」）。
         代价：本机任何用户都能连这个 0777 套接字（单用户桌面可接受）。
      4. `HOME=/var/lib/todesk`：service 以 root 跑，初始化 `~/.local/share/todesk_master` /
         `todesk_sos` 时撞上 `ProtectHome=read-only` + `ProtectSystem=strict` 的只读 `/root`，
         静默 exit 0（连 xlog 都不写）；指到 StateDirectory（0777、bwrap 的 `--bind /var /var`
         可写侧）绕开。
    - 排查：客户端日志 `~/.local/share/todesk/Logs/client_*.xlog`（腾讯加密，别去 grep），
      服务侧 `journalctl -u todeskd -f`。4.x 的 config/mmkv 备份在 `/var/lib/todesk/*.4x-bak`，
      config.ini 由 GUI 和 root 的 service 共用（`StateDirectory` 0777）。
    - **已知限制：部分弹框/菜单点开闪一下立即关闭**。5.x UI 是 GTK3 混 Chromium 组件，
      弹框是 X11 override-redirect/独立窗口；在 niri 的 xwayland-satellite 下拿不到预期的
      焦点/指针 grab，收到 focus-out 就按取消处理。4.x 纯 GTK3 也有同类 X11 输入问题；
      彻底修得动 niri/XWayland 或应用本身，暂不处理。
    - 上游下载口（`dl.todesk.com` / `newdl.todesk.com`）在腾讯 EdgeOne 机器人挑战后面：
      默认 UA 拿到几 KB JS 挑战页且 **HTTP 200**，必须带浏览器 UA（模块的 `curlOptsList`）；
      升级 = 改 version + 用同一 UA 的 curl 下载算 hash（命令在模块注释里）。

33. umbriel 是 noctalia 官方的 wlroots 合成器，**只是会话选择器里的可选测试会话**（greetd 的
    `session.default` 仍是 `niri`）。要点：
    - 上游 pin 的是 nixos-unstable，**不加** `inputs.nixpkgs.follows`（它要 wlroots 0.20.1+ / C++23），
      也没有 cachix —— 首次 switch 要本地编译 umbriel + `xdg-desktop-portal-umbriel`，很慢；
    - 输入 URL 用 `git+https://` 而不是 `github:`（后者走 `api.github.com`，未认证 60 次/小时的限额一满
      `nix flake lock` 就 403）；
    - 配置是 `dotfiles/umbriel/*.toml`（从 niri 的 KDL 逐条翻译，差异清单在 `dotfiles/umbriel/README.md`），
      键名随上游版本变，改完先 `umbriel config validate -c ~/.config/umbriel/config.toml`（子命令是
      `config validate`，`umbriel validate` 只打印 help；**warning 也算 exit 1**，目标状态是 0 warning）；
      已经踩过三次改名：`width/height` → `extent`（`e08cc76`）、animation 段的 `shader = "路径"`
      → `[effects.preset.*]` + `effect = "名字"`（`82b25e0` 那次全量 `nu` 带进来，症状是自定义动画
      静默失效、`umbriel effects` 的 Presets 表为空）、参数化动作从 `action:参数` 改成空格分隔
      （`d3bff0f`，`spawn:cmd` → `spawn cmd`、`workspace-switch:1` → `workspace-switch 1`，症状是
      validate 大量 `unknown action`、对应键位静默失效；迁移写法见 README 第 6 节）；
    - `modules/home/umbriel.nix` 刻意不 import 上游 `homeModules.default`：`programs.umbriel.settings` 只能写
      单文件、挡不住 `[include]` 引用的同目录文件，而且它会把 umbriel 再装进 `home.packages`。

34. Luciole（`modules/nixos/luciole.nix` + `inputs.luciole`）是 noctalia 官方的原生 Wayland 文件管理器
    （C++23 + OpenGL ES，无 Qt/GTK）。要点：
    - **装在系统层**（上游 `nixosModules.default` + `programs.luciole.enable`），不是 home-manager：
      NixOS 的 `xdg.portal` 模块把 `NIX_XDG_DESKTOP_PORTAL_DIR` 钉成
      `/run/current-system/sw/share/xdg-desktop-portal/portals`，而 nixpkgs 给 xdg-desktop-portal 的
      补丁是“设了 `XDG_DESKTOP_PORTAL_DIR` / `NIX_XDG_DESKTOP_PORTAL_DIR` 就只扫那一个目录、goto out
      忽略其它所有配置目录”。所以装在用户 profile 里的 `luciole.portal`（`/etc/profiles/per-user/keith/share/…`）
      对 portal 前端**不可见**，`FileChooser=luciole` 会被当成“未安装”静默跳过、落回 gtk。
      系统层安装靠 `xdg.portal` 模块的 `environment.pathsToLink = [ "/share/xdg-desktop-portal" … ]`
      把 `.portal` 链进那个目录。判据：`ls /run/current-system/sw/share/xdg-desktop-portal/portals`
      里应该有 `luciole.portal`（只有用户 profile 里有 = 白装）。
    - **umbriel 会话的 FileChooser 要显式写**：xdg-desktop-portal-umbriel 包自带的
      `share/xdg-desktop-portal/umbriel-portals.conf` 里本来就是 `FileChooser=luciole;gtk`，
      但 NixOS 会把 `xdg.portal.config.umbriel`（umbriel 模块设的 `default = [ "umbriel" "gtk" ]`）
      生成到 `/etc/xdg/xdg-desktop-portal/umbriel-portals.conf`，`/etc` 在 `XDG_CONFIG_DIRS` 里、
      优先级高于包里那份 `share` 版本，缺这一行就只剩 `default=umbriel;gtk` —— 而 `umbriel.portal`
      的 Interfaces 里没有 FileChooser，于是落回 gtk。所以 `modules/nixos/umbriel.nix` 里单独写了
      `config.umbriel."org.freedesktop.impl.portal.FileChooser" = [ "luciole" "gtk" ];`。
      niri 会话仍是 gtk；想让 niri 也用，在 `modules/nixos/niri.nix` 的 `xdg.portal.config.niri`
      里加同一行再重启 `xdg-desktop-portal`。
      注意：列在 `portals.conf` 里的后端如果“装了但运行时失败”，portal **不会**回退（`luciole;gtk`
      的回退只在“luciole 未安装”时生效），而它还很年轻。
    - 回收站 / SFTP / SMB / WebDAV 靠系统层的 `services.gvfs`（`modules/nixos/niri.nix`）：
      只装客户端库不够，得让 `gvfsd` / `gvfsd-trash` 能被会话 D-Bus 激活。可选 DNS-SD 发现还要
      `services.avahi.enable`（没开）。
    - **不**是默认文件管理器。想要：`xdg-mime default dev.noctalia.luciole.desktop inode/directory`。
    - 包是**本地编译**（既不在 cache.nixos.org 也没有 cachix），首次 `nr` 要编 C++；也不加
      `inputs.nixpkgs.follows`（上游自带 nixos-unstable pin，要较新的 wayland-protocols 与 C++23 编译器）。
    - **`-Werror=range-loop-construct` 卡编译**（2026-11-26，luciole revCount 476 / `8341cea`）：上游
      `meson.build` 里是 `warning_level=3` + `werror=true`，而 `src/fs/archive_type.cpp:71` 的
      `for (const auto [suffix, compression] : …)` 会让 GCC 报 “loop variable creates a copy from type
      `const std::pair<…>`” 直接失败（`cc1plus: all warnings being treated as errors`），整次 `nr` 停在
      `luciole-0.1.0.drv`。上游 main（`88bf6de`）还没修，所以 `modules/nixos/luciole.nix` 里对
      `inputs.luciole.packages.<system>.default` 做了一层 `overrideAttrs`：`postPatch` 用
      `substituteInPlace --replace-fail` 只把那一行改成 `const auto&`，**保留** werror。
      上游哪天改写了那一行，`--replace-fail` 会直接让构建报错 —— 那时把整段 override 删掉即可。
      顺手查过：新源码里 `for (const auto [` 只有这一处，改完就过。
    - wrapper 已经把 `ffmpeg` / `ffmpegthumbnailer` / `poppler-utils` / `7zz` / `xdg-terminal-exec` 塞进
      PATH，所以视频/PDF/加密 7z 缩略图与「在终端打开」开箱可用；终端靠 `xdg-terminal-exec` 自己发现。
    - 想钉偏好再加 `inputs.luciole.homeModules.default`（`settings` → 构建期 `luciole config validate`）；
      它会把同一个包再塞进 `home.packages`（同一 store 路径，无害），不传 `settings` 时没必要。

35. per-directory python（`modules/home/python.nix`）：**uv 管版本、direnv 管激活**，不走 pyenv，
    也别往 `home.packages` 里堆 `python311` / `python312`：
    - `home.path` 是 `buildEnv` 且没传 `ignoreCollisions`，两个 nixpkgs python 会同时提供
      `bin/python3` / `bin/python3-config`，装第二个就**构建失败**（同 devtools.nix 里 JDK 那条注释）；
      所以全局只有一个 `python3`（26.11 = 3.13.x，给 `#!/usr/bin/env python3` 和一次性脚本兜底），
      多版本一律交给 `uv`：解释器落在 `~/.local/share/uv/python`，不在 store 里、互不冲突，
      也不需要每个工程写一份 shell.nix；
    - 用法（目录级）：`py-pin 3.12` → 写 `.python-version` + `.envrc`（`use uv`）并 `direnv allow`；
      下次进入目录时 direnv 的 `use_uv`（生成在 `~/.config/direnv/lib/uv.sh`）跑
      `uv venv --python <版本> .venv` 并 `source .venv/bin/activate`。改版本 = 再跑一次 `py-pin`，
      规则是 `.python-version` 与 `.venv/pyvenv.cfg` 的 `version_info` 前缀不一致就**重建 `.venv`**
      （venv 是可重建物，不要往里放不可再生的东西）；`.venv/` / `.direnv/` 已在 `git.nix` 的全局
      ignore 里，`.envrc` 应当入库；
    - **首次拉某个版本要能出网**：uv 的 CPython 来自 GitHub Releases
      （`astral-sh/python-build-standalone`），本机直连 github.com 常超时（同第 23 条 mason 那批包），
      所以先开代理（Clash Party，mixed-port 10800）再 `HTTPS_PROXY=http://127.0.0.1:10800 uv python install 3.12`
      （或直接 `uv venv` 让它按需下载）。已经在 uv 缓存里的版本不需要网络；
    - uv 管的是**解释器**，项目依赖还是 `uv add` / `uv sync` 落在 `.venv` 与 `uv.lock`；
      **不要**在全局 python 上 `pip install`（store 只读，必然报 read-only）。要装跨项目的命令行工具
      用 `uv tool install <包>`，落点在 `~/.local/bin`（`shell.nix` 的 `sessionPath` 已含它）。

36. t3code（`modules/home/t3code.nix`，**当前未 import**，留着备查）：**不走 nixpkgs 的包**，自己 pin 上游官方 Linux deb。
    - 原因：`pkgsUnstable.t3code`（以及 master）只有 **0.1.8**，而且它是**从源码**构建 ——
      `fetchPnpmDeps` 要重拉整棵 monorepo 的 pnpm store（本机实测 **45 分钟**，daemon 没代理），
      再 `pnpm install` + TS/Electron 打包；`t3code-resource-monitor` 那个 Rust sidecar 还要
      cargo vendor（`static.crates.io` 直连读超时，`Failed to download tarball`）。
    - 现在的做法：`fetchurl` 拿 `T3-Code-<ver>-amd64.deb`（约 200 MiB）→ `dpkg-deb --fsys-tarfile`
      解包 → `cp -a` 到 `$out/opt/t3code`。**必须保持 deb 的 bundle 布局**（`t3code` 与
      `resources/` 同级），Electron 按 exe 所在目录找 `resources/app.asar`；只把带空格的
      `T3 Code (Beta)` 目录名换成 `t3code`。
    - `buildInputs` 照抄 nixpkgs `electron` 二进制包装的那串库（gtk3/gtk4 只是它的 buildInputs，
      **不是**运行库全集，别只抄 `electron_44.buildInputs`）；另加 `stdenv.cc.cc.lib`（node-pty
      的 prebuild 要 libstdc++）和 `libsecret`（keyring）。
    - `autoPatchelfIgnoreMissingDeps = [ "libc.musl-x86_64.so.1" ]`：`app.asar.unpacked` 里带了给
      musl 发行版用的 koffi / ffi-rs 预编译模块，本机 glibc 根本不会加载它们。
    - 删 `resources/app-update.yml`：store 只读，electron-updater 自更新不可能成功。
    - wrapper（`postFixup`）与 nixpkgs 那个对齐：PATH 前插 `git` / `gh` / `pkgsUnstable.codex`
      （coding agent 的 CLI 必须能被它 spawn 到），并 `--set-default T3CODE_CLOUDFLARED_PATH`
      指向 store 里的 cloudflared（否则 T3 Connect 会运行时下载）。
    - 可执行名是 **`t3code`**（deb 里的原名，不是 nixpkgs 的 `t3code-desktop`）；桌面项自己用
      `makeDesktopItem` 生成，`StartupWMClass=com.t3tools.T3Code`，图标装到
      `$out/share/icons/hicolor/…`（注意是 `icons/hicolor`，不是 `hicolor`）。
    - 升版本 = 改 `version` + `hash`：`curl -L -o t3.deb <release url>` 后取 `nix hash file --sri`。
      下载走 GitHub Releases，本机直连不通，要带代理（10800）。
    - 验证方式（不用开 GUI）：`nix-store --realise <drv>` 后跑 `$out/bin/t3code --version`，
      应输出 `0.1.12`；`ldd $out/opt/t3code/t3code | grep 'not found'` 应为空。

37. smartdns（`modules/nixos/smartdns.nix`）接系统解析，四个坑都踩过：
    - **模块默认 `bind = ":53"`（0.0.0.0）**，而 `tailscale0` 在 `firewall.trustedInterfaces` 里，
      照默认写等于把递归解析对整条 tailnet 开放 —— 必须显式 `127.0.0.1:53`，UDP（`bind`）和
      TCP（`bind-tcp`）两条都要写。
    - **Tailscale 会独占 resolv.conf**：`/run/resolvconf/exclusive/9999999 tailscale` 存在时，
      `networking.resolvconf.extraConfig` 里的 `name_servers="127.0.0.1"` 整段被忽略，系统照旧走
      100.100.100.100。必须先 `sudo tailscale set --accept-dns=false`；这条是**运行时偏好**，
      Nix 里声明不到（`services.tailscale.extraUpFlags` 只在有 `authKeyFile` 时才被使用）。
      关掉之后 Tailscale 不再写 `search`，tailnet 短名靠 `search_domains="tail119b56.ts.net"` 补；
      MagicDNS 本身仍在 100.100.100.100:53 上应答，所以把它挂在 `-group ts` 上即可。
    - **实测污染**：本机 DHCP DNS 查 `www.google.com` 返回 Facebook 段（223.5.5.5→104.244.42.197、
      119.29.29.29→157.240.7.20、MagicDNS→69.171.235.22），AAAA 还给 `2001::1`，而本机**没有 IPv6
      默认路由**（`ip -6 route show default` 为空，只有 tailscale0 的 fd7a:）→ 所以 `force-AAAA-SOA = true`
      整体关 AAAA；将来真有 v6 再删这一行。注意 `dns.alidns.com` 的 DoH 对 google 也返回 31.13.92.37
      （同样是 Facebook 段），只有 `doh.pub` / `dns.google` / `dns.cloudflare.com` 回真 Google 段。
      `speed-check-mode` 只排「连不通」的 IP，**不是**反污染开关。
    - **海外 DoH 依赖 10800**（Clash Party 的 mixed-port，另两个壳不常驻）：代理没起时那几路
      必然失败，但国内组照常应答、不需要重启 smartdns。`/cn/cn` 让 .cn 不排海外队列。
      万一以后 clash-party / FlClash 起了 TUN，DNS 会被 nft 劫持，smartdns 就退化成第二层。
    - 验证：`cat /etc/resolv.conf` 第一条应是 `nameserver 127.0.0.1`；
      `resolvectl` 不适用（无 systemd-resolved），用 `dig @127.0.0.1 www.baidu.com` /
      `getent hosts www.google.com`（AAAA 已被 SOA 掉）；缓存落盘在 `/var/cache/smartdns/smartdns.cache`
      （systemd `CacheDirectory`）。版本：26.11 是 47（unstable 48.4、上游 48.5），模块写死
      `pkgs.smartdns`，要换版本得连 `systemd.packages` / `environment.etc."default/smartdns"` 一起覆盖。

38. kitty（`modules/home/kitty.nix` + `dotfiles/kitty/`）：**自己 pin 上游 Release**，且刻意不用
    `programs.kitty` 模块。
    - 版本：26.11 的 `pkgs.kitty` 是 **0.49.1**，`pkgsUnstable` 也只到 **0.51.0**，上游 Release 已到
      **0.51.1**（2026-11-23），所以 `overrideAttrs` 顶 `version` / `src` / `goModules` 三样，
      其余（三个 patch、libxkbcommon runtime path、各平台依赖）沿用 nixpkgs 那份 —— 三个 patch 在
      0.51.1 上 `patch --dry-run` 实测全部打得上（`zsh-compinit.patch` 带 fuzz 2）。
    - `goModules` 必须重算：0.51.1 与 0.49.1 的 `go.sum` 差很多（klauspost/compress、
      doublestar、regexp2 改 `/v2` …），留旧 `vendorHash` 必然 "hash mismatch"。nixpkgs 的
      goModules FOD 就是 `cp -r vendor $out`，所以本地 `go mod vendor` 后 `nix hash path vendor`
      得到的值与 build 报的 `got:` 一致，不用等一次失败。
    - **不能用 `programs.kitty`**：HM 26.11 的 `modules/programs/kitty.nix` 无条件写
      `xdg.configFile."kitty/kitty.conf"`，会和整目录 out-of-store 软链冲突（同 foot 的坑，见第 13 条）。
      所以只 `home.packages = [ kitty ]` + `xdg.configFile."kitty".source = mkOutOfStoreSymlink`。
    - 配置是照 `dotfiles/ghostty/config` 逐条翻的，没有一一对应、需要知道的地方：
      `adjust-cell-height` → `modify_font cell_height 5`（`adjust_line_height` 0.51 已废弃）；
      `custom-shader = shader/cursor_warp.glsl`（Ghostty 专用 GLSL）→ 内置 `cursor_trail 1`
      （kitty 的自定义着色器是 Slang 管道，不能直接搬）；`gtk-single-instance` → 只有命令行
      `--single-instance`（`keys.kdl` 里现在还是裸 `kitty`）；`working-directory` /
      `adjust-cursor-thickness` /
      `gtk-wide-tabs` 在 kitty **没有**对应项；`mouse-scroll-multiplier = 1` 照抄会让滚轮发钝
      （kitty 默认 `wheel_scroll_multiplier 5.0`），所以保持默认；分屏用 0.51 的 splits 布局
      （`launch --location=vsplit|hsplit` + `neighboring_window` + `resize_window`）。
    - shell 集成**不用** HM 的 `enableZshIntegration`：kitty 的 zsh 集成是塞自己的 `.zshenv` 进 `ZDOTDIR`，
      里面先还原 `ZDOTDIR` 再 source 真正的 `~/.zshenv`，所以 `~/.zshrc`（starship、hm-session-vars、
      fzf-tab）照旧会被读，starship 不需要任何适配。注意配置里那个 `no-rc` **对 zsh 无效**
      （只影响 bash / ssh bootstrap），`shell_integration disabled` 才会真的不读 rc。
    - 本仓库已经装了 `kitty-scrollback.nvim`（`dotfiles/nvim/lua/plugins/kitty-scrollback.lua`），
      但它要的 kitty 侧键位（`allow_remote_control` + `kitten hints` / `launch --stdin-source=@screen_scrollback`）
      还没写进 `dotfiles/kitty/kitty.conf`，所以现在只会在 nvim 里响应 `KittyScrollbackGenerate*` 命令，
      按不了键就不进去。
    - 主题：noctalia 的模板清单里 **没有 kitty**（`builtin_ids` 与 `community-templates/` 都查过），
      所以 `dotfiles/kitty/themes/noctalia.conf` 是照 `dotfiles/ghostty/themes/noctalia` 手抄的
      快照，**换壁纸后不会自动更新**，要手工再抄一遍（或等上游出模板后改成 include 它）。

## 9. 改动流程（checklist）

1. **定位层**：系统级 → `modules/nixos/`；用户级 → `modules/home/`；纯配置 → `dotfiles/`。
2. **加包**：优先用 `programs.*` 模块；没有再退到 `home.packages` / `environment.systemPackages`（用 `with pkgs;`）。
3. **新模块**：写文件后必须在 `home/keith/default.nix` 或 `hosts/nixos-adol/default.nix` 的 `imports` 里注册 —— Nix 不会自动发现。
4. **风格**：2 空格缩进、nixfmt-rfc-style；函数头写成 `{ pkgs, ... }:`，空一行再写 `{`；注释用中文，解释「为什么」而不是「做了什么」。
5. **验证**：先 `nix eval ...toplevel.drvPath --impure`；再按需 `nixos-rebuild build` / `switch`（都带 `--impure`）。走 store 软链或构建期读取的改动（`tmux`、`rime`、`noctalia`、`fontconfig`）**必须** rebuild 才生效；`nvim` / `ghostty` / `foot` / `mpv` / `niri` / `yazi` / `umbriel` / `starship` 是 out-of-store 软链，保存即生效（见第 5 节表）。
6. **提交**：仓库历史是简短自由格式、无 CI。一次提交只做一件事，别把 `flake.lock` 的大范围更新和功能改动混在一起。
7. **结构变更顺手更新 `openwiki/`**：新增/删除模块、改 `imports` 列表、改软链方式、新增陷阱这类“会让下一个
   人找错文件”的改动，跑一次 `mode="update"`（做法见文末 OpenWiki 段）。纯参数微调可以不跟。

<!-- OPENWIKI:START -->

## OpenWiki

This repository has a generated `openwiki/` evidence index. It is optional just-in-time context, not required startup reading.

- Do not enumerate, preload, or search wikis at task start. Use retrieval when the user asks for it, when unfamiliar architecture or dependency behavior materially affects the task, or when source inspection leaves an important uncertainty. Stop once the question is grounded.
- When those conditions apply and OpenWiki retrieval tools are available, use `openwiki_search` for just-in-time context and `openwiki_read` for the relevant complete sections. If search returns `workspace_required`, ask which listed workspace to use and retry with its ID.
- Use `openwiki_list_workspaces` or `openwiki_list_wikis` when workspace membership itself needs to be discovered.
- If the retrieval tools are unavailable, read `openwiki/quickstart.md` and follow its links to the relevant pages.
- Treat source code and tests as authoritative. A brief's unknowns and review items are verification gaps, not automatic requirements.
- Prefer the narrowest quiet validation that proves the changed behavior. Preserve complete failure output.

Use the repository's documented maintenance process to refresh generated pages after source changes. Check its configuration and completed runs before relying on automatic updates. Do not hand-edit generated OpenWiki pages unless explicitly asked; prefer updating source code/docs and letting OpenWiki regenerate.

### 本仓库的具体做法

- **页面正文入库**（`openwiki/**/*.md`），运行态不入库：`.gitignore` 按具体路径忽略 `openwiki/.claims/`、
  `openwiki/.page-manifest.json`、`openwiki/.last-update.json`。产物是**公开仓库**，所以正文里只允许写
  仓库外文件的**路径**（`~/.ai-api.zsh`、`~/.config/nixos/extra-hosts`），**绝不写内容**。
- **不会自动更新**：曾经生成过 `.github/workflows/openwiki-update.yml`（每天 cron + 开 PR），已删 ——
  它需要 GitHub 侧 `OPENAI_API_KEY` secret、每天给这个个人配置仓推文档 PR，噪音大于收益。
  所以「改完源码顺手更新 wiki」靠**人和 agent 手动触发**，AGENTS.md 里没有任何自动化兜底。
- **怎么更新**（在 pi 里）：`openwiki_begin(root="/home/keith/nix-config", mode="update", language="zh")` →
  `openwiki_submit_plan` 只交**需要改的页** → 逐页 `next_page` / `write` / `submit_page` → `openwiki_finish`。
  终端里等价命令是 `npx -y openwiki@0.9.0 --update`（Ink TUI，需要真终端，非 TTY 会报
  `Raw mode is not supported`）。
- **什么时候值得更新**：新增/删除模块、改 `imports` 列表、改 dotfiles 挂载方式、新增已知陷阱 —— 也就是
  **改动会让人找错文件**的时候。纯参数微调（换包版本、调键位）不必逐页跟进，等攒一批再 update。
- **证据格式**：claims 一律 `repo://<相对路径>#Lx-Ly`，行号必须真实存在（越界会报
  `Evidence does not resolve` 而整页提交失败）；不要引用仓库外文件的内容。
- **第一次生成是 `mode="init"` 的 16 页**，结构见 `openwiki/index.md`；`quickstart.md` 是路由表
  （按「我想改 X」查文件），新增页面时记得在 `index.md` 与分类 `index.md` 里挂链接。
- **`mode="update"` 结束时会重写 `AGENTS.md` 的 `OPENWIKI` 块**：整段被换成上游的通用说明，
  `### 本仓库的具体做法` 与 `### billion-context（上下文压缩）的触发条件` 两小节会被直接删掉
  （2026-11-16 实测）。所以跑完 openwiki **提交前先 `git diff AGENTS.md`**，被删就从上一个提交里
  取回来（`git show HEAD:AGENTS.md | sed -n '/^### 本仓库的具体做法/,/^<!-- OPENWIKI…END -->/p'`）。
  **不要在正文里写出完整的 END 标记**（哪怕包在反引号里）：那两个标记各只允许出现一次，否则下一次
  `openwiki_begin` 直接报「managed markers are malformed or duplicated」，整个 run 起不来。

### billion-context（上下文压缩）的触发条件

- 阈值是**插件默认值**，本机 `~/.pi/agent/settings.json` 里没有覆盖
  （只 `"npm:billion-context"` 这一条启用记录）：约 **75%** 上下文窗口时开始提示压缩（下限 45%），
  **95%** 强制截断兜底；单次折叠的**最小范围 5000 token**，压缩时保留最后 3 条消息 + 约 5000 token 原文。
- 也就是说：**不用手工管理上下文**，长会话里压缩提示会自己出现（`acp_status` / `acp_cache` 可查账）。
  这条只影响会话内的对话历史，与 `openwiki/` 无关 —— 两个系统互不依赖。

<!-- OPENWIKI:END -->
