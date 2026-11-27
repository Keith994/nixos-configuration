---
type: module-group
title: 图形应用：浏览器、微信与媒体处理
description: GUI 应用的分组规则，以及"什么时候需要额外包一层"的三个真实案例：Chrome/Zen 的 Wayland 与输入法参数、微信的静态 fcitx 插件、mpv 的 mpris 与 mpvpaper 的手动开关。
tags: [gui, browsers, wechat, mpv, wayland, ime, home-manager]
verified:
  - by: openwiki/0.9.0
    at: 2026-11-27T03:15:15.509Z
sources:
  - id: openwiki-source-9164e62855883ece2845cb88
    resource: repo://dotfiles/claude/statusline.sh
  - id: openwiki-source-e951c8c4170cbec7b576eca8
    resource: repo://dotfiles/cny/rate.sh
  - id: openwiki-source-466b7726e5f0cb7ad7e1362c
    resource: repo://dotfiles/niri/scripts/mpvpaper-toggle.sh
  - id: openwiki-source-66c3f203c3a225f65edba29c
    resource: repo://dotfiles/niri/scripts/satty-last.sh
  - id: openwiki-source-2cec771cca85063296737913
    resource: repo://dotfiles/pi/extensions/cny-cost.ts
  - id: openwiki-source-9a566fdf05a77e44bcb80840
    resource: repo://modules/home/apps.nix
  - id: openwiki-source-c4dd510f07334d0b798f7c1a
    resource: repo://modules/home/browsers.nix
  - id: openwiki-source-198d43897b10554b90163cd5
    resource: repo://modules/home/claude.nix
  - id: openwiki-source-1209ee8c7c216805ef77e4ec
    resource: repo://modules/home/cny.nix
  - id: openwiki-source-c3d5182208fc32a9e35b84e2
    resource: repo://modules/home/media.nix
  - id: openwiki-source-99489169648133d793e7cf21
    resource: repo://modules/home/vscode.nix
  - id: openwiki-source-cb4f6da9ff8e972d0bcfbcb0
    resource: repo://modules/home/wechat.nix
generated: { by: "pi", at: "2026-11-16T06:32:09.025Z" }
---

# 图形应用

## 分组规则

| 文件 | 收纳标准 |
| --- | --- |
| `modules/home/apps.nix` | 有 GUI、**没有** `programs.*` 模块、也**不需要**额外命令行参数或环境变量的 |
| `modules/home/browsers.nix` | 两个浏览器共用"强制原生 Wayland + 走 fcitx5"的诉求，所以合并 |
| `modules/home/wechat.nix` | 要往启动环境里塞变量，所以单独一个模块 |
| `modules/home/media.nix` | 看图 / 标注 / 播放三个工具各自带一点额外约束（窗口形态、dotfile 怎么挂） |

判断标准不是"程序大类"，而是**要不要包一层**。一个应用一旦需要 `wrapProgram`、额外 CLI 参数、或者必须出现在某个 session 变量里，它就不能待在那个 `home.packages = with pkgs; [ ... ]` 的平铺列表里——因为列表项本身无法表达"只给我这个程序设变量"。

## 浏览器：两个，但需求一样

`programs.chromium` 的 `package` 指到 `pkgs.google-chrome`（用 HM 的 Chromium 模块管理 Chrome），三个参数缺一不可：

```nix
commandLineArgs = [
  "--ozone-platform=wayland"          # niri 下强制原生 Wayland
  "--enable-wayland-ime"              # fcitx5 / Rime Wayland 输入
  "--wayland-text-input-version=3"
];
```

**两边都没有抢默认浏览器**：Chrome 那边是 HM 模块的默认值（`xdg.mimeApps` 不设），Zen 那边 `setAsDefaultBrowser` 刻意没开。要改就 `xdg-mime default ...`——因为 `~/.config/mimeapps.list` 是仓库外的手工文件，HM 的 `xdg.mimeApps` 写它会和手工内容撞车（同一条理由见下面媒体那节的注释）。

Zen 走 `inputs.zen-browser` 的 `homeModules.beta`：

- 装出来命令是 **`zen-beta`**，裸 `zen` 不要直接用；
- `env.MOZ_ENABLE_WAYLAND = "1"` 强制 Wayland；**输入法不需要额外变量**，因为 `modules/nixos/fcitx5.nix` 的 `waylandFrontend` 已经让 GTK 走 text-input 协议；
- 自更新与遥测由模块 `mkDefault` 成 `DisableAppUpdate` / `DisableTelemetry`，配置里不重复写；
- 换通道的三个选项写在注释里：`beta`（现在用的）、`twilight`（nightly，产物由该 flake 自己转存）、`twilight-official`（直接取 Zen 官方产物，但官方会覆盖旧文件导致 hash 失配）。

这个 flake 内部复用 HM 的 `mkFirefoxModule`，所以 `profiles` / `policies` / `settings` / `bookmarks` 与 `programs.firefox` 是同一套写法——这也是为什么它能作为 `homeModules` 直接 import 进 home 配置。

## 微信：一个"静态插件"的坑

这是全仓库最值得读的包装案例，因为它推翻了一个常见假设：**它不是缺动态库**。

`readelf -d opt/wechat/wechat` 里没有任何 `libQt*`——这个 AppImage 把 Qt 和 fcitx 的 platforminputcontext 插件**静态**编进了那个一百多 MB 的主程序（`strings` 里能查到 `QFcitxPlatformInputContextPlugin`）。静态插件只在 `QT_IM_MODULE` 指到它时才启用，而这个变量谁都没设：会话里只有 `dotfiles/niri/environment.kdl` 的 `XMODIFIERS=@im=fcitx`（走 XIM），实测对微信无效，于是中文一个都打不进去。

修法是**只包微信这一层**：

```nix
wechat = pkgs.symlinkJoin {
  name = "wechat-ime";
  paths = [ pkgsUnstable.wechat ];
  nativeBuildInputs = [ pkgs.makeWrapper ];
  postBuild = ''wrapProgram $out/bin/wechat --set QT_IM_MODULE fcitx'';
};
```

三个选择各自有理由：

- **`symlinkJoin` 而不是 `writeShellScriptBin`**：desktop 文件、图标都留在包里；`share/applications/wechat.desktop` 的 `Exec` 是裸的 `wechat`，靠 PATH 命中这个 wrapper。
- **不做会话级变量**：fcitx5 是 `waylandFrontend = true`，其它 Qt/GTK 应用靠 text-input / input-method 协议，全局设 `QT_IM_MODULE` / `GTK_IM_MODULE` 反而会让它们绕开 Wayland 前端。
- **`fcitx` 不写成 `fcitx5`**：fcitx5-qt 两个 key 都认，但社区踩坑记录全是 `fcitx`。

包取自 `pkgsUnstable`（26.05 = 4.1.1.4，unstable = 4.1.1.8），unfree 放行跟着 `pkgsUnstable` 走，所以 `modules/nixos/base.nix` 的白名单里**不再**需要 `"wechat"`（见 [包源与缓存](../mechanisms/package-sources-and-caches.md)）。

## `apps.nix`：为什么这些不需要包一层

列表内容：`obsidian`、`feishu`、`claude-code`、`opencode`、`pkgsUnstable.emacs-pgtk`、`localsend`、`telegram-desktop`、`pkgsUnstable.gui-for-singbox`、`libreoffice-fresh`、`nautilus`（`vscode` 那一行注释着——它已经拆到 `modules/home/vscode.nix` 自己修版本了，见下面）。

它们能平铺的共同原因是**环境已经就位**：`modules/nixos/niri.nix` 已经导出了 `NIXOS_OZONE_WL=1` 与 `ELECTRON_OZONE_PLATFORM_HINT=auto`，所以 Electron 应用（obsidian、feishu）不用各自再包一层；telegram-desktop 是 Qt6 + `wrapQtAppsHook`，`XDG_SESSION_TYPE=wayland` 会让它自己选 Wayland。

各自值得记的：

- **claude-code**：本体在这里，但它的运行时配置**不在**仓库里：`~/.claude/settings.json` 会被 `bili plugin install claude` 写托管块（代理入口、hooks），所以 HM 不接管它；仓库里只跟踪状态栏脚本，`modules/home/claude.nix` 把它单文件软链到 `~/.claude/statusline.sh`。状态栏是 `settings.json` 的 `statusLine.command` 指过去的，展示目录/分支/模型/上下文进度条/费用/两个额度窗口，数据来自 Claude Code 从 stdin 送的 JSON（`.context_window.used_percentage`、`.cost.*`、`.rate_limits.*`、`.prompt_cache.hit_ratio`）。字段全部做了空值兜底，jq 不在就直接什么都不输出——状态栏崩了不影响会话。
- **费用显示人民币**：Claude Code 的 statusline JSON 里只有 `cost.total_cost_usd`，**没有**货币选项，所以换算在脚本里做：`rate=$("$HOME/.local/bin/cny-rate")` 取汇率，再把 `c` 乘上 `r` 打印成 `¥%.2f`（不足一分钱时 `¥%.3f`）。汇率本身由 `modules/home/cny.nix` 那条软链提供，取的是 **DeepSeek 双币价目表**隐含的 USD→CNY（英文页是 `$`、中文页是元，两页交叉相除取中位数），每天 09:00 之后第一次调用时后台重抓一次、缓存落 `~/.cache/cny/usd-cny`，抓不到就沿用旧值、再不行兜底 6.75。`~/.local/bin/cny-rate` 是 claude 状态栏和 pi 的 `cny-cost` 扩展**共用**的一份，两边口径才不会漂。
- **vscode**：`modules/home/vscode.nix`，`overrideAttrs` 复用 nixpkgs 的 drv 只换 `version` / `src` / `rev`（26.05 与 unstable 都只有 1.144.0，要 1.146.0 只能自己顶上）。代价是 hash 是自己的、cache.nixos.org 不会命中，首次 switch 本地解包 + patchelf 几分钟（纯 I/O，不编译）；unfree 放行照旧在 `base.nix`。

- **localsend**：可执行文件名是 `localsend_app`；局域网收文件要在 `modules/nixos/base.nix` 放行 53317（TCP+UDP），否则只能发不能收。
- **telegram-desktop**：`meta.mainProgram` 是 `Telegram`（大写），Wayland app-id 是 `org.telegram.desktop`，niri 里 `Mod+T` 走 `scripts/switch.sh` 聚焦/启动它。
- **gui-for-singbox**：必须取 unstable（26.05 pin 的 1.23.2 上游已删 tag，`fetchFromGitHub` 永久 404）；只给壳，内核由 GUI 运行时下到 `~/.config/GUI.for.SingBox/`；不在 cache.nixos.org 上（`meta.hydraPlatforms = [ ]`），首次 rebuild 是本地编译 pnpm 前端 + Go/wails，很慢；GTK/WebKit 原生 Wayland，不需要包装参数。
- **libreoffice-fresh**：26.05 的 `libreoffice` 其实是 still 线，显式写 fresh；选它的三点理由——不是 unfree（不动白名单）、cache.nixos.org 有缓存、GTK3 原生 Wayland 且 fcitx5 走 GTK 输入模块最省心；`langs` 里已含 zh-CN，中文界面自带。

## 媒体三件套

### imv：只补两件事

`programs.imv.settings` 里只写深色背景（`1e1e2e`，配 noctalia 的纯黑主题）、启动显示浮层、以及把 `n`/`<Shift+n>` 绑到 `next`/`prev`——imv 默认翻图只有 `←`/`→`（`hjkl` 都用来平移画面），补上 vim 的 `n`/`N` 习惯。**特意不动默认的 `p`**：那个是"把当前图片路径打到 stdout"，脚本里要用。窗口形态（浮动 + 80%）在 `dotfiles/niri/rules.kdl` 里按 app-id 配，不在这个模块。

### satty：只做"打开已有图片来画"

这一组**刻意不引入 grim / slurp**：截图入口是 niri 内置动作（`screenshot` / `screenshot-screen` / `screenshot-window`，落盘路径由 `config.kdl` 的 `screenshot-path` 决定）+ noctalia 的 `screenshot-region` / `screenshot-annotate` IPC。satty 的定位是**标注器**。

- `Mod+Shift+A` → `dotfiles/niri/scripts/satty-last.sh`：用 `find -printf '%T@ %p\n'` 取最新一张（文件名带空格，按行处理、不用 `ls`），失败时用 `noctalia msg notification-show` 弹通知（noctalia 接管了 `org.freedesktop.Notifications`，`notify-send` 装不装都无所谓）。
- 窗口形态由 niri 的 `rules.kdl` 按 `app-id="com.gabm.satty"` 配成 open-floating + 80%，所以配置里**不要**再开 `fullscreen`（那会盖掉浮动）。
- `resize = { mode = "smart"; }` 必须写成内联表：nixpkgs 26.05 的 satty 0.20.1 只认这种写法，`resize = "smart"` 会 TOML 解析报错。
- `copy-command = "wl-copy"`——satty 自己不带剪贴板实现，所以 `wl-clipboard` 是硬依赖。
- `output-filename` 与 mpv 的 `screenshot-directory` 都指向 `~/Pictures/Screenshots`，这样"标注最新一张"对两者都成立。

### mpv：为什么要 `override`

```nix
(pkgs.mpv.override { scripts = [ pkgs.mpvScripts.mpris ]; })
```

裸 mpv 不实现 MPRIS，挂上脚本之后 noctalia 的媒体组件（`dotfiles/noctalia/config.toml` 的 `[widget.media]`）和键盘媒体键才能看到并控制它。`youtubeSupport` 是 nixpkgs wrapper 的默认值，不用显式打开。

配置用**两个单文件** out-of-store 软链（`mpv.conf`、`input.conf`）而不整目录：mpv 会把播放进度写进 `~/.config/mpv/watch_later/`，整目录软链的话这些状态会掉进仓库里。改完存盘即生效（见 [dotfiles 挂载机制](../mechanisms/dotfiles-mounting.md)）。

### mpvpaper：只装包 + 手动开关

`mpvpaper` 往 layer-shell 的 `background` 层画视频，而 noctalia 的静态壁纸也在那一层——两边同时画谁在上取决于层序，属于"看运气"，所以**刻意不写 `spawn-at-startup`**，只提供 `dotfiles/niri/scripts/mpvpaper-toggle.sh`（`Mod+Shift+W`）手动开关。

- 视频目录默认 `~/Videos/wallpapers`（`MPVPAPER_DIR` 覆盖）；**刻意不放在 `~/Pictures/Wallpapers`**——那是 noctalia 壁纸面板的图片目录，混进视频会多出打不开的条目。
- 关闭靠 `pgrep -x mpvpaper` / `pkill -x mpvpaper`（`-f` 之后它自己 daemon 化、没有 pidfile），所以 `procps` 是显式装的，不靠系统闭包碰巧有。
- 实际命令 `mpvpaper -f -p -o "no-audio loop hwdec=auto" "$output" "$video"`。`-p`（被全屏窗口盖住时暂停）在 man 里自称是 hack、各合成器表现不一，更可靠的是 `~/.config/mpvpaper/{pauselist,stoplist}`（写程序名，用 `pidof` 匹配）。别把 `-s`（auto-stop）与 `-n SECS`（幻灯片）记混。

## 为什么不是"直接 `xdg-open`"

终端里的 `open` 命令（`modules/home/open.nix`）按 MIME 挑程序，而不是 alias 到 `xdg-open`——根因就在这一层：`~/.config/mimeapps.list` 是**仓库外的手工文件**，里面只有 `image/*` → imv 和 http(s) → Chrome，`text/plain`、Office、pdf 都没默认项。所以 `xdg-open` 对源码/文档/PDF 会走系统兜底，而 `open` 自己按扩展名和 MIME 判断（目录 → yazi、源码 → nvim 前台、图片 → imv、音视频 → mpv…）。

同一决定的第二面：`open` **不把程序写进 `runtimeInputs`**，一律按 PATH 探测。因为 nvim/mpv/imv/yazi 由其它模块装，重复声明会多拉闭包，而 mpv 还会绕开上面那个挂了 mpris 的 `override`。细节见 [终端栈](../systems/terminal-stack.md)。

## 相关内容

- [桌面会话：niri、greetd 登录器与 noctalia](../systems/desktop-session.md) —— 这些应用依赖的 session 变量从哪来
- [dotfiles 挂载机制](../mechanisms/dotfiles-mounting.md) —— 单文件 vs 整目录软链的判据
- [包源与二进制缓存](../mechanisms/package-sources-and-caches.md) —— unfree 放行跟着 `pkgsUnstable` 走
