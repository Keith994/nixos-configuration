---
type: system
title: 终端栈：zsh、starship、ghostty/foot、tmux 与 open
description: 终端相关模块如何协作：zsh 的补全与历史取舍、nr/nb/nc/nu 四个别名的代理注入边界、sessionPath 前插带来的 __HM_SESS_VARS_SOURCED 陷阱、starship 的 configPath 必须与落点一致且要能写、ghostty 与 foot 的分工与重载语义、tmux 构建期读配置的三处例外、open 为什么不把程序写进 runtimeInputs。
tags: [terminal, zsh, starship, ghostty, foot, tmux, open, sessionPath]
verified:
  - by: openwiki/0.9.0
    at: 2026-12-03T06:36:15.278Z
sources:
  - id: openwiki-source-e17953c102e012232005ab85
    resource: repo://modules/home/foot.nix
  - id: openwiki-source-d4969d19bb944175f072f8e6
    resource: repo://modules/home/ghostty.nix
  - id: openwiki-source-72d51ef1ccf507841ba3ce1e
    resource: repo://modules/home/open.nix
  - id: openwiki-source-225883766e192aae0df53e77
    resource: repo://modules/home/shell.nix
  - id: openwiki-source-ba9a529b0a97beedf27413e9
    resource: repo://modules/home/starship.nix
  - id: openwiki-source-402a71263c2a6dab489280ac
    resource: repo://modules/home/tmux.nix
generated: { by: "pi", at: "2026-11-27T03:15:15.509Z" }
---

# 终端栈

五个模块一起构成"打开终端就能干活"的那一层。它们的共同点是**都要处理配置文件的落点**，而落点决定"改完要不要 rebuild"（见 [dotfiles 挂载](../mechanisms/dotfiles-mounting.md)）。

## 一、zsh：补全优先级和别名的代理边界

`programs.zsh` 的基础设置没什么可讲的（emacs keymap、`AUTO_CD`、10000 行历史、`ignoreAllDups` + `share`）。真正有价值的是 `initContent` 里那几段 **fzf-tab 调优**，每条都对应一个具体症状：

| 症状 | 设置 | 为什么 |
| --- | --- | --- |
| 打 `readme` 匹配不到 `README`，打 `format` 匹配不到 `clang-format` | `zstyle ':completion:*' matcher-list` 三级 | zsh 默认只做**大小写敏感的前缀匹配**，候选在进 fzf 面板**之前**就被筛掉了，光调 fzf 没用。三级规格"一个接一个试、第一个出候选的生效"，所以**越宽松放越后面**，否则打一个字母候选就被冲爆 |
| 面板里的过滤跟 zsh 那层不一致 | `zstyle ':fzf-tab:*' fzf-flags --ignore-case` | 面板内过滤是另一套，fzf 默认 smart-case（查询里出现大写就变敏感） |
| 面板一开就被莫名其妙的条件过滤，看着像没触发 | `zstyle ':fzf-tab:*' query-string input` | 预填默认是 `prefix→input→first`，当前词为空时（空命令行、`git ` 这种参数位）前两个都空，于是拿**第一个候选**当查询词 |
| Tab 不能上下移动候选 | `fzf-bindings 'tab:down' 'shift-tab:up'` | |
| `cd` 时想看目录内容 | `fzf-preview 'eza -1 --color=always $realpath'` | 依赖 `cli.nix` 装的 eza |
| 补全时先弹一个菜单再进 fzf | `zstyle ':completion:*' menu no` | fzf-tab 要自己接管候选 |

最后一行 **`bindkey '^I' fzf-tab-complete`** 是个刻意的抢绑定：`cli.nix` 的 `programs.fzf.enableZshIntegration` 会生成 `source <(fzf --zsh)`，它排在 fzf-tab 之后并把 `^I` 重绑成 `fzf-completion`（顺带引入 `**` 触发器）。fzf-tab 官方要求 `^I` 的**最后**绑定者是它自己，所以在 `initContent` 末尾抢回来。代价：`ls **<Tab>` 那个自带补全失效。

结尾 `source ~/.ai-api.zsh` 读的是**仓库外的密钥文件**（不在版本库内），文件不存在时只是报一条 source 失败，不影响其余配置。

### 1.1 四个 nix 别名的代理注入边界

```nix
proxy    = "http://127.0.0.1:10800";
proxyEnv = "http_proxy=${proxy} https_proxy=${proxy} all_proxy=${proxy}";
noProxy  = "localhost,127.0.0.1,::1,192.168.0.0/16,10.0.0.0/8,172.16.0.0/12";
```

- **`nr` / `nb` / `nu` / `nup` 带代理，`nc` 不带**。前四个会抓 flake 输入；`nc` 在输入都在 store 里时不需要网络，**留一条代理没起时也能用的路**——代理端口没人监听时，带代理的命令会直接连接失败。
- 代理只作用于**被启动的客户端进程**：真正下载 store 路径的是 `nix-daemon`，它不继承任何 shell 变量。所以这里受益的只是 flake 输入抓取（github.com / api.github.com）。
- `nr`/`nb` 写成 `sudo env …`：`sudo` 会清环境，必须由 `env` 把变量递给**被 sudo 启动的那个进程**。
- 会求值的都带 `--impure`（要读仓库外的 `~/.config/nixos/extra-hosts`）；`nu` 只锁输入不求值，不用加。
- **`nu` 不用 sudo**（只写 `flake.lock`、抓输入，不碰 store），且 `--flake ~/nix-config` 让它任何目录都能跑；位置参数仍是 input 名，`nu nix-cachyos-kernel` 可以只动内核 pin。
- `nup` 是 `scripts/nix-update.sh` 的软链（`home.file.".local/bin/nix-update"`），里面 `nix flake lock` **继承**这里的变量，而脚本内部的 `sudo nixos-rebuild` 拿不到（sudo 清环境）。
- `vpn` / `unvpn` 只改**当前 shell** 的环境，大写变体给只认大写变量名的程序。端口 **10800** 是全仓库统一值（同时被 `modules/home/noctalia.nix` 的 `noctalia-proxy` 使用）。

### 1.2 `sessionPath` 与 `__HM_SESS_VARS_SOURCED` 陷阱

```nix
home.sessionPath = [ "$HOME/.local/share/npm-global/bin" ];
```

HM 把 `sessionPath` / `sessionVariables` 写进 `/etc/profiles/per-user/keith/etc/profile.d/hm-session-vars.sh`（那里是**追加路径**，不是覆盖，所以能安全地和其它包共存）。但那个脚本开头有一段守卫：

```sh
if [ -n "${__HM_SESS_VARS_SOURCED-}" ]; then return 0; fi
__HM_SESS_VARS_SOURCED=1
export __HM_SESS_VARS_SOURCED      # ← 关键：它自己也 export
```

**后果**：`__HM_SESS_VARS_SOURCED` 一旦被导出，就会被所有子进程继承；新开的 shell 跑到守卫处直接 `return`，于是 `nr` 之后**新开的终端也看不到新加的 PATH**，看起来像"改了没生效"。这正是 npm 全局 prefix 那次事故的根因。

判据与解法：

```bash
grep -n 'npm-global' /etc/profiles/per-user/keith/etc/profile.d/hm-session-vars.sh   # 生成物里到底有没有
env -u __HM_SESS_VARS_SOURCED zsh -lc 'command -v <命令>'                            # 能命中 = 就是守卫问题
unset __HM_SESS_VARS_SOURCED && exec zsh -l                                          # 当前终端就地修复
```

**从旧会话拉起的 GUI 程序（包括 pi 本身）也继承了这个变量**，所以改完 `sessionPath` / `sessionVariables` 后必须**从新终端重开**那个程序，而不是只 `nr` 一下。

## 二、starship：两个"静默失败"点

```nix
programs.starship.configPath = "${config.xdg.configHome}/starship.toml";
xdg.configFile."starship.toml".source =
  config.lib.file.mkOutOfStoreSymlink "${starshipDir}/starship.toml";
```

1. **`configPath` 必须和 `xdg.configFile` 的落点逐字一致**。指到不存在的路径时 starship **静默**回退到内置默认配置——自定义 toml 被整个忽略，看起来就是"配置没生效"，全程没有任何报错。
2. **必须可写**，所以走 out-of-store 软链而不是普通 source：noctalia 的 starship 模板先把调色板渲染到 `$XDG_CACHE_HOME/noctalia/starship-palette.toml`，再由 `apply.sh` 把 `palette = "noctalia"` + 带 marker 的调色板块**合并进** `~/.config/starship.toml`（`cat > "$config_file"`，写穿软链）。指向只读 store 时日志里会刷 `[hook_runner] hook failed`（只读文件系统）。

由此产生一套"双文件"约定：

- `dotfiles/starship/starship.toml` = **运行中的那份，每次换壁纸都被 poc/重写，被 `.gitignore` 忽略，不在版本库内**；
- `dotfiles/starship/starship.toml.orig` = 手写原始版，**进版本库**。要改提示符就改这个。

代价是运行中那份一旦缺失（新机器、`git clean -xdf`、手滑删掉），`~/.config/starship.toml` 就是**悬空软链**，starship 再次静默回退默认配置。所以有 `home.activation.starshipSeedConfig`：

```sh
dst=.../starship.toml
if [ ! -e "$dst" ]; then run install -m 0644 .../starship.toml.orig "$dst"; fi
```

**只在缺失时动手**（`! -e`），绝不覆盖 noctalia 已注入的内容。想手动重置回原始版：`cp dotfiles/starship/starship.toml.orig dotfiles/starship/starship.toml`。

## 三、ghostty 与 foot：为什么两个都留着

分工：**ghostty 是交互主终端**（GPU 渲染、shader、主题），**foot 是轻量常驻 server**（`footclient` 秒开，给 `Mod+B` 的 btop、`Mod+E` 的 yazi 用）。两者的连接方式不同，这是关键差异：

- ghostty 每个窗口是独立进程；
- foot 走 **server 模式**：`dotfiles/niri/startup.kdl` 用 `spawn-sh-at-startup "foot --server"` 拉起一个，各窗口是连到它的 `footclient`。所以**模块里刻意不设 `programs.foot.server`**——再开一个等于两个进程抢同一个 `$XDG_RUNTIME_DIR/foot-<WAYLAND_DISPLAY>.sock`。

### 3.1 两者都是整目录软链，且都不能再设 `settings`

```nix
xdg.configFile."ghostty".source = ...mkOutOfStoreSymlink ".../dotfiles/ghostty";
xdg.configFile."foot".source    = ...mkOutOfStoreSymlink ".../dotfiles/foot";
```

理由是**相对路径按配置目录解析** + **noctalia 要往里写**。ghostty 只链 `config` 单文件时踩的三件事（源码注释里有完整版）：

1. `~/.config/ghostty` 变成真实目录、里面只有一条软链，于是 `custom-shader = shader/cursor_warp.glsl` 解析成不存在的 `~/.config/ghostty/shader/`，启动日志固定一条 `warning(generic_renderer): error loading custom shaders err=error.FileNotFound`——仓库里那三个 shader 白放；`themes/dankcolors` 读到的也是仓库外手工拷的那份。
2. noctalia 的 ghostty 模板把调色板写到 `$XDG_CONFIG_HOME/ghostty/themes/noctalia`，落在**仓库外**，仓库里那份 `themes/noctalia` 成了永不更新的旧快照。
3. 丢掉了"改完保存即生效"。

foot 侧同理（`themes/noctalia` + 往 `foot.ini` 顶部插 `include=…` 行）。

**共同约束**：一旦设了 `programs.ghostty.settings` / `programs.foot.settings`，HM 会想在 `ghostty/config`、`foot/foot.ini` 下落文件，与整目录软链**冲突**，只能退回单文件链。

### 3.2 重载语义完全不同

| 终端 | 改完配置 |
| --- | --- |
| ghostty | 新窗口即生效（它每次开窗读配置） |
| foot | **只在启动时读一次**，必须重启 server：`pkill foot` 后重登会话，或手动补一条 `foot --server`。**`SIGUSR1`/`SIGUSR2` 只切 `[colors-dark]`/`[colors-light]`，不是重载配置** |

### 3.3 包来源：取上游 flake（`inputs.ghostty`）

```nix
programs.ghostty.package = inputs.ghostty.packages.${pkgs.stdenv.hostPlatform.system}.default;
```

为什么不再走 `pkgsUnstable.ghostty`：nixos-26.05 钉在 1.3.1，`nixos-unstable` 那条线也落后，而上游 flake 自带 Zig 工具链与 GTK 依赖，能拿到当前发布版（`1.4.1-dev`）。

两条硬约束：

- **不要给 `inputs.ghostty` 加 `nixpkgs.follows`**：上游 `nix/package.nix` 按它自己 pin 的 nixpkgs 构建（Zig 0.17 / GTK 4.22 / fontconfig 2.18），跟随 26.05 会版本错配；它的缓存也是照那份构建的。
- **substituter 得自己配**：上游 `nixConfig` 作为 input 不生效，`ghostty.cachix.org` 的地址与 key 写在 `modules/nixos/base.nix`。但**别指望一定命中**：实测当前 drv（`9bgz53c6fgnqv9zy4hcl7klacmx20y5k-ghostty-1.4.1-dev+19da8d4-nix`）的 narinfo 是 **404**，tag `v1.4.0` 也是 404，所以首次 `nr` 预期本地 zig build。

历史：2026-09 曾接上游 flake 的 nightly `tip` 分支并配上 `ghostty.cachix.org`，实测**启动后黑屏**，于是整体回滚到 `pkgs.ghostty`。现在接的是上游默认分支的包（不是 nightly），但黑屏风险仍存在——真出问题时把 `package` 那一行改回 `pkgs.ghostty`（并删掉 base.nix 里的 ghostty substituter/key 与 flake.nix 的 input）。其它两条教训依旧成立：`pkgs.ghostty-bin` 只支持 darwin（macOS `.dmg` 重打包），Linux 上没用。

## 四、tmux：一半构建期读、一半必须显式链接

```nix
programs.tmux.extraConfig = builtins.readFile ../../dotfiles/tmux/tmux.conf;
```

`tmux.conf` 是**构建期读进 store** 的，所以**改完必须 rebuild**——这是本仓库里少数几个"dotfiles 里改了但需要 nr"的文件之一（对比 nvim/niri/ghostty/foot 都是即时生效）。

但两个文件走不了这条路，因为它们不是 tmux 自己 `source` 的、而是**被外部程序按固定路径找**：

```nix
xdg.configFile."tmux/.gitmux.conf".source = ../../dotfiles/tmux/.gitmux.conf;
xdg.configFile."tmux/tmux-nerd-font-window-name.yml".source = ...;
```

- `tmux.conf` 的 `status-right` 直接调用 `gitmux`，它默认读 `$HOME/.config/tmux/.gitmux.conf`；
- 插件 `nerd-font-window-name` 从 `$HOME/.config/tmux/` 读自己的 yml。

路径不存在时**对应段落静默变空**（状态栏少一截、窗口名不带图标），不报错——所以这两个文件必须显式链接。`gitmux` 本体来自 `home.packages`。

版本上钉了 **3.6b**（nixpkgs 默认已到 3.7b），只 `overrideAttrs` 改 `version` + `src`，构建参数沿用上游（3.6b 的 configure 同样支持 systemd/sixel/utempter/utf8proc）。升级 = 改 version 和 fetch tag + 重算 hash。

## 五、`open`：按 MIME 挑程序，但程序一律走 PATH 探测

Linux 没有 macOS 那个 `open`，所以 `modules/home/open.nix` 用 `writeShellApplication` 造了一个。它**不**只是 `alias open=xdg-open`，因为 `~/.config/mimeapps.list` 是**仓库外的手工文件**（不在版本库内），里面只有 `image/*` → imv 和 `http(s)` → Chrome，`text/plain` / Office / pdf 全没有默认项——那些类型 `xdg-open` 要么静默失败，要么被 Chrome 抢走。

优先级表（`open_one` 的 case 分支顺序）：

| 类型 | 程序 | 前台/后台 |
| --- | --- | --- |
| 目录 | `yazi`（没装则 `ls -A`） | 前台 |
| 带 scheme（`xxx://`、`mailto:`、`tg:`） | `xdg-open` | 后台 |
| `text/html`、`xhtml` | `xdg-open`（算文档但要看渲染） | 后台 |
| `text/*` + `application/{json,xml,javascript,yaml,toml,sql,shellscript}` + `inode/x-empty` | `nvim` → `vim` → `vi` | **前台**（终端程序后台化拿不到输入） |
| `image/*` | imv | 后台 |
| `audio/*`、`video/*` | mpv | 后台 |
| pdf / postscript | zathura → mupdf → okular → evince | 后台 |
| Office（docx/odt/doc/xls/ppt/rtf） | libreoffice → soffice | 后台 |
| 其它 | `xdg-open` 兜底 | 后台 |

两个设计要点：

1. **`runtimeInputs` 里只有 `coreutils` / `file` / `util-linux`/`xdg-utils`，没有 nvim / mpv / imv / yazi**。它们已由别的模块装进用户 profile，而 `media.nix` 用的是**挂了 mpris 的 `pkgs.mpv.override`**——在这里再写一份 `pkgs.mpv` 会多拉一个闭包，还会让 `open video.mp4` 起的 mpv 和媒体键看到的那只**不是同一份配置**。改成 PATH 探测后，探测不到就退 `xdg-open`，从非登录 shell（ssh、cron）调用也不会硬失败。
2. **GUI 程序用 `setsid --fork … >/dev/null 2>&1 </dev/null`** 而不是 `&` + `disown`：foot/zsh 退出时仍可能把子进程带走。

`pick` 返回非 0（而不是打印空串）表示"一个都没装"，所以不会出现"挑选成功但执行空命令"这种静默失败。

## 相关内容

- [dotfiles 挂载](../mechanisms/dotfiles-mounting.md) —— 哪些目录是软链、哪些必须 rebuild
- [构建与回滚](../operations/build-update-and-rollback.md) —— `nr`/`nu` 的实际执行路径
- [陷阱索引](../operations/known-pitfalls.md) —— 按症状查（fzf-tab、starship 静默回退、foot 重载都在里面）
