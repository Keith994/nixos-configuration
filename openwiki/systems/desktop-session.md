---
type: system
title: 桌面会话：从 greetd 登录到 noctalia shell
description: 按「登录进程 → 会话 → 应用」的顺序讲整条链路：greetd 的包装脚本解决了哪两个环境缺失、greeter.toml 为什么只能走 tmpfiles 软链、niri 系统模块与 dotfiles/niri 的分工与 include 顺序、environment 块的作用范围与代理为什么默认注释、fcitx5 的 waylandFrontend 为什么禁止全局 QT_IM_MODULE、启动项顺序与 noctalia 的 wrapper，以及 noctalia 两层配置与 state 层的模板选择。
tags: [desktop, niri, greetd, noctalia, fcitx5, session, cursor]
verified:
  - by: openwiki/0.9.0
    at: 2026-12-03T06:36:15.278Z
sources:
  - id: openwiki-source-27257b43efb3685583b05d6f
    resource: repo://dotfiles/niri/config.kdl
  - id: openwiki-source-2538b04e5868950e38e4f957
    resource: repo://dotfiles/niri/environment.kdl
  - id: openwiki-source-483738338f486a1f6ea1136e
    resource: repo://dotfiles/niri/startup.kdl
  - id: openwiki-source-70bc5ab08513528ed19374dc
    resource: repo://modules/home/niri.nix
  - id: openwiki-source-a8c217c1cfd6348abcc9ea0d
    resource: repo://modules/home/noctalia.nix
  - id: openwiki-source-2528fbdbac0bc2807915711c
    resource: repo://modules/nixos/bluetooth.nix
  - id: openwiki-source-74b9a4c2e7f89ed2723914c2
    resource: repo://modules/nixos/fcitx5.nix
  - id: openwiki-source-2e2c2cc009fae34a231103b3
    resource: repo://modules/nixos/greetd.nix
  - id: openwiki-source-b9ad4f64d814b2aca1205aad
    resource: repo://modules/nixos/icons.nix
  - id: openwiki-source-f7659af9221e25231878040d
    resource: repo://modules/nixos/niri.nix
  - id: openwiki-source-e115da416fe2166567e67e95
    resource: repo://modules/nixos/noctalia.nix
generated: { by: "pi", at: "2026-12-03T06:36:15.278Z" }
---

# 桌面会话

整条链路是一条单行道，任何一环的环境缺失都会以"登录后某个东西不工作"的形式出现：

```
greetd (root, 系统服务)
  └─ greeter 用户 → noctalia-greeter-start（包装脚本）
       └─ dbus-run-session → noctalia-greeter-session
            └─ 选中 niri.desktop → 用户会话（keith）
                 └─ niri → spawn-at-startup 的子进程（继承 environment{}）
```

## 一、登录进程：greetd 与它的包装脚本

`services.greetd.settings.default_session` 指向一个 `writeShellApplication`，**不是**直接指向 `noctalia-greeter-session`。这一层不是装饰，它补两个 greetd 服务自身环境里缺的东西：

1. **`XDG_DATA_DIRS`**：greeter 靠它找 `*.desktop` 会话文件。NixOS 只把 session data 写进 `/etc/set-environment` 供**登录后**的用户会话使用；`niri.desktop` 只出现在 `displayManager.sessionData` 里，不在 `/run/current-system/sw/share/wayland-sessions`。所以脚本里显式导出 `${config.services.displayManager.sessionData.desktops}/share`。
2. **`dbus-run-session`**：会话包装脚本要用它起会话总线，而 greetd 服务的 PATH 里没有 dbus——所以 `runtimeInputs = [ pkgs.dbus ]`。

这两个导出只作用于 greeter 自己的进程树，不影响 greetd 之后拉起的用户会话。

**`greeter.toml` 只能落在 `/var/lib/noctalia-greeter/`**：greeter 没有 `--config` 之类的入口，路径是写死的。所以用 `systemd.tmpfiles` 的 `L+` 规则把它软链进 store——`L+` 的含义是"每次 activation 强制重建这个软链"，正好匹配"内容由 nix 决定"的语义。注意 tmpfiles 的 `argument` 类型是 string，必须插值成路径字符串，不能直接给 derivation。

配套的服务：`services.accounts-daemon`（用户列表与头像；greeter 的选择界面靠它）与 `security.polkit`（shell 里"同步外观到 greeter"用 pkexec 提权）。`pkgs.noctalia-greeter` 必须进 `environment.systemPackages`——外观同步的 helper 只接受 root 所有、且路径链不可被用户写的二进制。

greeter 的 `cursor.theme` / `cursor.size` / `keyboard.layout` 与 niri 会话保持字面一致（见第四节）。

## 二、niri：系统模块管能力，dotfiles 管配置

| 层 | 文件 | 内容 |
| --- | --- | --- |
| 系统 | `modules/nixos/niri.nix` | `programs.niri.enable`、pipewire + wireplumber、portal 路由、`xwayland-satellite`、两个 ozone 环境变量 |
| 用户 | `modules/home/niri.nix` | 只有一行：整目录 out-of-store 软链 |
| 配置 | `dotfiles/niri/` | `config.kdl` 及被 include 的文件、`scripts/` |

用户层之所以只有一行，是因为 niri 的配置目录必须**可写**：noctalia 的 niri 模板要往这个目录里写 `noctalia.kdl`，还要往 `config.kdl` 里追加 `include "noctalia.kdl"`。指向只读 store 会让这些写入直接失败（原理见 [dotfiles 挂载](../mechanisms/dotfiles-mounting.md)）。

`xwayland-satellite` 是**独立的包**而不是 niri 的一部分：niri 自己不做 XWayland，它按需启动 `xwayland-satellite` 并与之通信。少了它，X11 应用（微信、部分 Electron）根本起不来。

两个 ozone 变量放在 `environment.sessionVariables`（系统级）而不是 `environment.kdl`：它们要在**整个系统**生效（包括从 systemd 拉起的会话），而且 `NIXOS_OZONE_WL=1` 是 nixpkgs 约定俗成的开关，Chromium 系与 Electron 系都会读。

### `config.kdl` 的 include 顺序是有语义的

```
rules.kdl → animations/glide.kdl → environment.kdl → keys.kdl
→ layouts.kdl → noctalia.kdl → startup.kdl → machine-custom.kdl
```

KDL 的 include 是**文本拼接**，后面的声明覆盖前面的同名项。所以：

- **`noctalia.kdl` 排在 `keys.kdl` 之后**：noctalia 写进来的 bind（`Mod+Space` 开 launcher 之类）会覆盖手写里同名的那条。这是"主题/组件优先"的选择，代价是手写键位可能被静默顶掉——排查某个键位没反应时先看这个文件。
- **`machine-custom.kdl` 放最后**：机器特定覆盖一切，而且它**不进版本库**（`.git/info/exclude` 挡着），改它不需要 rebuild 也不需要提交。它不存在时 niri 会报 include 缺失，那是预期噪音。
- `environment.kdl` 必须在 `keys.kdl` 之前只是习惯；真正要紧的是它必须在所有 spawn 之前被解析——niri 先解析完整个配置再执行 startup，所以位置不敏感。

`config.kdl` 里几个不显眼但影响体感的设置：

- `prefer-no-csd`：让支持 CSD 的应用放弃客户端装饰，标题栏由 niri 画。
- `clipboard { disable-primary; }`：关掉 PRIMARY 选区，避免中键粘贴的意外。
- `debug { honor-xdg-activation-with-invalid-serial }`：noctalia 的通知按钮/窗口激活需要它，否则点通知没反应。
- `deactivate-unfocused-windows` + `wait-for-frame-completion-before-queueing` + `disable-cursor-plane true`：一组渲染/焦点相关的工作区调优。
- `screenshot-path "~/Pictures/Screenshots/Screenshot from %Y-%m-%d %H-%M-%S.png"`：niri 内置截图动作的落盘路径，**不依赖 grim/slurp**。

## 三、会话环境：`environment.kdl` 的两类读者

`environment {}` 里的变量只对 **niri 自己 spawn 的进程**生效。走 systemd/D-Bus 拉起的进程（`ENVIRONMENT` 来自登录会话）拿不到——这就是为什么同一个请求在两种进程里可能带不同的 `lang=`（字体匹配、locale 判定都会因此不同）。

四个值得单独说的：

- **`LANG "zh_CN.UTF-8"`** 依赖系统层 `i18n.extraLocales` 真的生成了这个 locale，否则 foot 警告 `invalid locale`、其它程序静默退回 `C`。
- **`XMODIFIERS "@im=fcitx"`**：这是 XIM 协议给 **XWayland** 应用用的，服务名是 `fcitx`（不是 `fcitx5`）。
- **光标三分量**：`XCURSOR_THEME` / `XCURSOR_SIZE` 在这里，`cursor { xcursor-size / xcursor-theme }` 在 `config.kdl` 顶部，`greeter.toml` 里还有一份。不设 `XCURSOR_THEME` 时 xcursor 会去找名为 `default` 的主题（本机没有），于是合成器自己画的边缘/移动光标、以及 Qt/XWayland/Electron 各自回退内置箭头——表现就是"光标混用"。
- **代理三行默认注释掉**：`http_proxy`/`https_proxy`/`all_proxy` 一旦在会话级打开，**所有**子进程都带代理，代理没跑时等于全断网。所以默认只保留 `no_proxy`，需要整体走代理时再手动打开三行；只想让 noctalia 走代理就用它的 wrapper（见第五节）。

`MOZ_ENABLE_WAYLAND` 与 `QT_QPA_PLATFORMTHEME=gtk3` 是"让应用别退到 X11 / 别自己找主题"的两条常规设置。`XDG_MENU_PREFIX=nixos-` 让应用能看见 nixpkgs 生成的 `.desktop` 汇总。

## 四、输入法：`waylandFrontend` 决定了不能设 `QT_IM_MODULE`

`i18n.inputMethod.type = "fcitx5"` 加上 `fcitx5.waylandFrontend = true`：Wayland 原生应用通过 `text-input` / `input-method` 协议**直接**和 fcitx5 通信。

由此推出一条硬约束：**不要**在 `environment {}` / `sessionVariables` 里设 `QT_IM_MODULE` / `GTK_IM_MODULE` / `SDL_IM_MODULE`。设了之后 Qt/GTK 会走自己那套 DBus 输入法前端，**绕过** Wayland 的 text-input 路径——fcitx5 官方也建议 unset。

例外是"静态编进二进制的应用"：微信那个 AppImage 把 fcitx 的 platforminputcontext 静态编译进了主程序，只认 `QT_IM_MODULE`，所以单独给它套 `wrapProgram --set QT_IM_MODULE fcitx`（见 [桌面应用](../apps/desktop-applications.md)）。**只给那一个程序**，不进全局环境。

rime 是 fcitx5 的一个 addon，用 `(fcitx5-rime.override { rimeDataPkgs = [ rime-ice ]; })` 注入词库；rime 的用户目录还需可写（原因见 [rime 特例](../mechanisms/dotfiles-mounting.md)）。`kdePackages.fcitx5-qt` 而不是顶层 `fcitx5-qt` 是因为 26.05 里 Qt5 版已迁到 kdePackages 命名空间。

启动用 `spawn-sh-at-startup "fcitx5 -r -d"`：`-r` 是"替换已有实例"，避免重登后出现第二个 fcitx5 抢 D-Bus 名字；`-d` 是 daemon 化。

## 五、启动项：顺序与"谁该带代理"

```
fcitx5 -r -d      → 输入法先起来，后面启动的 GUI 才注册得上
emacs --daemon    → daemon 先起，emacsclient 才有得连
noctalia-proxy    → bar / 通知 / 剪贴板历史 / 锁屏 / OSD 全在里面
clash-party       → 代理前端 + 内核（它是 noctalia 与其它程序走 10800 的前提；可执行名是 mihomo-party）
foot --server     → 终端 server，后面 Mod+Return / Mod+E 都走 footclient
```

两条设计决策：

- **noctalia 启动的是 `noctalia-proxy` 而不是 `noctalia`**。wrapper 里单独注入 `HTTP_PROXY`/`HTTPS_PROXY`/`ALL_PROXY` + `NO_PROXY`，只让 noctalia 自己的天气/Wallhaven 请求走 10800，而 niri 的 `environment` 保持干净。**已知代价**：noctalia 的子进程会继承，所以从它的 launcher 里启动的程序也会走代理。
- **`programs.noctalia.systemd.enable = false`**：不用 systemd user service，因为用服务就得另开 `launch_apps_as_systemd_services`，否则重启服务会把 noctalia 启动的所有程序一起带走。用 `spawn-at-startup` 那条简单链路更符合"合成器是会话根"的模型。

`clash-party` 在这个位置有个隐含依赖：它晚于 noctalia 启动，而 noctalia 的天气请求走代理——代理还没起来的那几秒会失败一次，不影响后续。常驻的代理前端**只有 Clash Party**（`GUI.for.SingBox` 那行在 `startup.kdl` 里注释掉了，FlClash 也不再 import，同时开会互抢 TUN 与路由规则）；它的 mixed-port 要在 GUI 里手动改成 **10800**，那是运行态设置（Electron 的 userData 目录），不在仓库里。

## 六、noctalia 的两层配置与 state 层

```
~/.config/noctalia/config.toml          ← 仓库软链，只读，优先级低（217 行，分节：bar / control_center / idle /
                                          lockscreen_widgets / notification / shell / theme / wallpaper / widget.*）
~/.local/state/noctalia/settings.toml   ← GUI/IPC 写的，优先级高
```

由此产生两条实践规则：

- **改仓库里的 `config.toml` 不生效时，先看 state 层**。模板选择（`[theme.templates]` 的 `builtin_ids` / `community_ids`）也在 state 层——仓库那份里的列表只是低优先级默认值。判断"某个模板会不会跑、会写哪些文件"，要看 state 文件与 `~/.local/state/noctalia/community-templates/`。
- **`checkConfig = true`** 让构建期跑 `noctalia config validate`，键名写错直接 rebuild 失败。这是仓库里少见的"构建期验证配置语义"的点，值得保留。

`modules/nixos/noctalia.nix` 只负责它依赖的**系统服务**（upower、power-profiles-daemon）——缺了对应组件，bar 上那几项就是灰的，不会报错。wifi 在 `base.nix`（NetworkManager），蓝牙已经从这里的 `noctalia.nix` 拆到 **`modules/nixos/bluetooth.nix`**：那边只管 `hardware.bluetooth.enable` + BlueZ 调优，不依赖桌面 shell 存不存在，面板/图标照旧由 noctalia 消费系统 BlueZ。

## 七、光标与图标的字面一致性

三处字面量必须同时是 `Bibata-Modern-Ice` / 24：

| 位置 | 作用 |
| --- | --- |
| `modules/nixos/icons.nix` | 装 `bibata-cursors`（**system 级**，greeter 用户也解析得到） |
| `modules/nixos/greetd.nix` | `greeter.toml` 的 `cursor.theme` / `cursor.size` |
| `dotfiles/niri/environment.kdl` + `config.kdl` | `XCURSOR_THEME` / `XCURSOR_SIZE` / `cursor { xcursor-size }` |

`icons.nix` 同时装 papirus（`startup.kdl` 注释里那套 gsettings 设置写的名字）、adwaita（兜标准名与 symbolic 图标）、`glib` 与 `gsettings-desktop-schemas`——只有命令没有 schema 时 `gsettings` 会报 `No such schema`。

## 相关内容

- [屏幕共享走 xdpw](screen-sharing-portal.md) —— portal 路由为什么不是默认那条
- [dotfiles 挂载机制](../mechanisms/dotfiles-mounting.md) —— `noctalia.kdl` 为什么必须可写
- [陷阱索引](../operations/known-pitfalls.md) —— 会话变量、locale、光标混用的定位手法
