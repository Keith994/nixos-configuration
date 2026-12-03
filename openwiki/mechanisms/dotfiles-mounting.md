---
type: mechanism
title: dotfiles 挂载机制：out-of-store 软链与写回
description: 本仓库最核心的机制——为什么用 mkOutOfStoreSymlink 而不是 home.file、整目录与单文件的取舍依据（写回型消费者 vs 状态型消费者）、绝对路径写死的代价、rime 为何反而要 activation 拷贝，以及哪些渲染产物刻意不入库。含完整的「文件 → 挂载方式 → 是否需要 rebuild」矩阵。
tags: [dotfiles, symlink, out-of-store, home-manager, activation, noctalia]
verified:
  - by: openwiki/0.9.0
    at: 2026-12-03T06:36:15.278Z
sources:
  - id: openwiki-source-ea70eb6c045047448e446296
    resource: repo://.gitignore
  - id: openwiki-source-9164e62855883ece2845cb88
    resource: repo://dotfiles/claude/statusline.sh
  - id: openwiki-source-65c0e15693ae5cdc19674ab7
    resource: repo://dotfiles/ghostty/config
  - id: openwiki-source-198d43897b10554b90163cd5
    resource: repo://modules/home/claude.nix
  - id: openwiki-source-1209ee8c7c216805ef77e4ec
    resource: repo://modules/home/cny.nix
  - id: openwiki-source-1dbe87c72d7722d2679b93f2
    resource: repo://modules/home/fontconfig.nix
  - id: openwiki-source-e17953c102e012232005ab85
    resource: repo://modules/home/foot.nix
  - id: openwiki-source-d4969d19bb944175f072f8e6
    resource: repo://modules/home/ghostty.nix
  - id: openwiki-source-c3d5182208fc32a9e35b84e2
    resource: repo://modules/home/media.nix
  - id: openwiki-source-70bc5ab08513528ed19374dc
    resource: repo://modules/home/niri.nix
  - id: openwiki-source-b3cd1565d6fcc0ff480ce13e
    resource: repo://modules/home/nvim.nix
  - id: openwiki-source-805cd24fa0018678f6becb01
    resource: repo://modules/home/rime.nix
  - id: openwiki-source-ba9a529b0a97beedf27413e9
    resource: repo://modules/home/starship.nix
  - id: openwiki-source-402a71263c2a6dab489280ac
    resource: repo://modules/home/tmux.nix
  - id: openwiki-source-3a66a807e17c5a2c6b505e18
    resource: repo://modules/home/yazi.nix
generated: { by: "pi", at: "2026-12-03T06:36:15.278Z" }
---

# dotfiles 挂载机制

## 一句话

`modules/home/*.nix` 里的 `xdg.configFile` 有两种写法，差别不在风格而在**文件会不会被程序写**：写成 `source = ../../dotfiles/x` 得到的是 `~/.config/x → /nix/store/…`（只读、mtime 恒 0）；写成 `mkOutOfStoreSymlink …` 得到的是 `~/.config/x → ~/nix-config/dotfiles/x`（可写、mtime 正常）。

## 为什么不用默认的 `home.file`

HM 默认把文件放进 store 再软链过去。对静态配置没问题，但在这台机器上有三类消费者会直接失败：

1. **写回型**：noctalia 的主题模板要往被软链的文件里写东西（`cat > "$config_file"`）。指向 store 就报"只读文件系统"，日志里刷一片 `[hook_runner] hook failed`。
2. **mtime 型**：librime 用文件 mtime 判断配置是否需要重新合并（`ConfigNeedsUpdate()` 比较 `build/default.yaml` 里记录的 timestamps）。store 文件 mtime 恒为 0 → **改内容不改 mtime → 配置改了但输入法还是旧的**，这是最容易被误诊成"配置写错了"的一类。
3. **相对路径型**：ghostty / foot 的配置里的相对路径是按**配置目录**解析的。单文件软链时 `~/.config/ghostty` 是真实目录、里面只有一条 `config` 软链，于是 `custom-shader = shader/cursor_warp.glsl` 指向不存在的 `~/.config/ghostty/shader/`。

附带收益：改完保存即生效，不用 rebuild、不用 switch。

## 挂载矩阵

| 仓库内文件 | 挂载方式 | 落点 | 改完要 rebuild？ |
| --- | --- | --- | --- |
| `dotfiles/nvim/`（整个目录） | out-of-store 软链 | `~/.config/nvim` | 否 |
| `dotfiles/niri/`（整个目录） | out-of-store 软链 | `~/.config/niri` | 否（niri 自己重载 config） |
| `dotfiles/ghostty/`（整个目录） | out-of-store 软链 | `~/.config/ghostty` | 否 |
| `dotfiles/foot/`（整个目录） | out-of-store 软链 | `~/.config/foot` | 否，但**必须重启 foot server** 才读新配置 |
| `dotfiles/yazi/`（整个目录） | out-of-store 软链 | `~/.config/yazi` | 否 |
| `dotfiles/mpv/mpv.conf`、`mpv/input.conf`（两个单文件） | out-of-store 软链 | `~/.config/mpv/` | 否 |
| `dotfiles/starship/starship.toml`（单文件，可写） | out-of-store 软链 | `~/.config/starship.toml` | 否 |
| `dotfiles/claude/statusline.sh`（单文件，可执行） | out-of-store 软链 | `~/.claude/statusline.sh` | 否 |
| `dotfiles/cny/rate.sh`（单文件，可执行） | out-of-store 软链 | `~/.local/bin/cny-rate` | 否 |
| `dotfiles/pi/extensions/cny-cost.ts`（单文件） | out-of-store 软链 | `~/.pi/agent/extensions/` | 否，但 pi 侧扩展在**会话启动**时加载，要 `/reload` 或重开 pi |
| `dotfiles/fontconfig/fonts.conf` | 普通 `source` | `~/.config/fontconfig/fonts.conf` | **是** |
| `dotfiles/noctalia/config.toml` | `programs.noctalia.settings`（构建期 validate） | 由模块决定 | **是** |
| `dotfiles/tmux/tmux.conf` | `builtins.readFile` 读进 store | 内联进生成的配置 | **是** |
| `dotfiles/tmux/.gitmux.conf`、`tmux-nerd-font-window-name.yml` | 普通 `source` | `~/.config/tmux/` | **是** |
| `dotfiles/herdr/config.toml`（单文件，可写） | out-of-store 软链 | `~/.config/herdr/config.toml` | 否 |
| `dotfiles/rime/default.custom.yaml` | activation 里 `install` 一份可写副本 | `~/.local/share/fcitx5/rime/` | **是** |
| `dotfiles/emacs/`（Doom 的 `~/.doom.d`） | **无挂载**（未部署） | — | — |

## 整目录 vs 单文件：判断依据是"程序会不会往这个目录里新建文件"

**必须整目录**的四个，都是 noctalia 模板的写回目标：

| 目录 | 模板写什么 | 顺带还改什么 |
| --- | --- | --- |
| `dotfiles/niri/` | 新建 `noctalia.kdl` | 往 `config.kdl` 追加 `include "noctalia.kdl"` |
| `dotfiles/foot/` | 新建 `themes/noctalia` | 往 `foot.ini` 插 `include=…` 行 |
| `dotfiles/ghostty/` | 新建 `themes/noctalia` | 往 `config` 追加/改写 `theme = noctalia` |
| `dotfiles/yazi/` | 整份覆盖 `theme.toml` + 渲染 `flavors/noctalia.yazi/` | — |

它们**不只是改已有文件，还要新建文件**——单文件软链根本无处安放这些新文件。ghostty 那条注释还额外记录了反面教训：以前只链 `config` 单个文件，结果仓库里那三个 shader 白放、`themes/dankcolors` 读的是仓库外手工拷的那份、noctalia 写的主题落在仓库外（`.gitignore` 里那条规则也就白写）。所以 `dotfiles/ghostty` 现在是整目录链。

代价有两条，动手时留意：

- 程序自己写的东西**直接出现在仓库里**：`ya pack` 装的 `dotfiles/yazi/{flavors,plugins}`、noctalia 渲染的主题文件，`git status` 里会多出未跟踪/已修改文件。要不要提交由你决定。
- `~/.config/<app>` 这个路径本身是**符号链接**——不要以为在仓库外新建同名文件能覆盖它，改动一律落在 `dotfiles/` 里。
- 整目录链之后**不能**再设 `programs.foot.settings` / `programs.ghostty.settings`：HM 会想在 `foot/foot.ini`、`ghostty/config` 下落文件，和整目录软链直接冲突。

**必须单文件**的是 mpv：`~/.config/mpv/` 是 mpv 自己写状态的地方（`watch_later/` 播放进度、`script-opts/`）。整目录链会让这些状态文件掉进仓库。同理 starship 只链 `starship.toml` 一个文件——它的目录里没有别的需要写的东西。

`dotfiles/claude/statusline.sh` 是第三个单文件案例，但理由不同：**`~/.claude/` 根本不是配置目录**，里面是 `projects/`、`sessions/`、`shell-snapshots/`、`plugins/` 这些运行态；而 `~/.claude/settings.json` 会被 `bili plugin install claude` 写托管块（代理入口 + hooks），交给 HM 会和那套写入打架（`modules/home/claude.nix` 的注释里写了完整理由）。所以只把状态栏脚本这一个文件链过去，`statusLine.command` 仍然写死在仓库外的 settings.json 里。可执行位来自仓库文件本身（git 记 100755），软链执行时按目标文件权限走——忘了 `chmod +x` 提交，状态栏就是空的。

`modules/home/cny.nix` 那两条是同一个模式、不同落点：`dotfiles/cny/rate.sh` → `~/.local/bin/cny-rate`、`dotfiles/pi/extensions/cny-cost.ts` → `~/.pi/agent/extensions/`。前者**不在 `.config` 下**（它是给 claude 状态栏和 pi 扩展调的命令，而 `~/.local/bin` 已经在 `home.sessionPath` 里），后者所在目录由 pi 自己写 `settings.json`、npm 装的插件也落在 `~/.pi/agent/`，所以同样只链单文件。汇率缓存写在 `~/.cache/cny/`（仓库外），不归 Nix 管。

## 绝对路径写死的代价

`mkOutOfStoreSymlink` 把**绝对路径**写进软链目标。本仓库统一写成 `${config.home.homeDirectory}/nix-config/dotfiles/…`，也就是说：

- **仓库必须留在 `~/nix-config`**。换目录要同步改 9 个模块：`nvim.nix`、`ghostty.nix`、`foot.nix`、`niri.nix`、`yazi.nix`、`media.nix`、`starship.nix`、`claude.nix`、`cny.nix`。
- 用 `config.home.homeDirectory` 而不是硬编码 `/home/keith`，至少让"用户名变了"这一维度自动跟随；`nix-config` 这一段是写死的。
- 这些是 **home-manager 生成期**的软链，所以改了链接目标本身要 `home-manager switch`（或 `nr`）；改被链接的文件内容才不用。

## Rime：为什么连软链也不能用

`modules/home/rime.nix` 是唯一一个**完全不走软链**的：`home.activation.rimeUserConfig` 用 `cmp -s` 比较内容，变了才 `install` 一份可写副本，并 `rm -f "$rimeDir/build/default.yaml"` 强制下次启动重新合并。

原因就是前面那两条：mtime 恒 0 让"改配置不生效"，只读软链让 Rime 回写 `default.custom.yaml` 时报 `failed to save config to stream`。写成软链无论指 store 还是指工作区都得面对其中一个（指工作区能解决写回，但 mtime 依赖仍然不成立）。`cmp` 判断的代价很小，且只重新合并配置、不重建词库。

## 写回型配置的兜底：starship 的播种

`~/.config/starship.toml` 指向 `dotfiles/starship/starship.toml`，而**那个文件不入库**（每次换壁纸都被 noctalia 注入 `palette = "noctalia"` + 一段带 marker 的调色板块）。手写原始版跟踪在同目录的 `starship.toml.orig`。

于是有一个静默陷阱：目标文件不存在时，这个软链是**悬空的**，而 starship 遇到悬空 `configPath` 会**静默回退内置默认配置**、全程零报错——看起来就像"配置没生效"。所以 `home.activation.starshipSeedConfig` 在 `[ ! -e "$dst" ]` 时从 `.orig` 拷一份过去。**只在缺失时动手**，绝不覆盖 noctalia 注入好的内容。

同理 `programs.starship.configPath` 必须和 `xdg.configFile."starship.toml"` 的落点完全一致，指到不存在的路径同样是静默回退。

## 刻意不入库的渲染产物

`.gitignore` 按**具体路径**忽略，不用 `**/noctalia*` 这种宽规则——那会连带命中手写的 `dotfiles/noctalia/` 目录，而 noctalia 会把那里所有 `*.toml` 合并加载，被忽略就等于"改了配置不生效 / 提交时漏文件"。

不在版本库内的：`dotfiles/niri/noctalia.kdl`、`dotfiles/foot/themes/noctalia`、`dotfiles/ghostty/themes/noctalia`、`dotfiles/umbriel/noctalia.toml`、`dotfiles/umbriel/float-animation.toml`（Mod+F 切浮动时由 `float.sh` 短暂生成）、`dotfiles/yazi/theme.toml`、`dotfiles/yazi/flavors/noctalia.yazi/`、`dotfiles/starship/starship.toml`。

`openwiki/` 不适用这条规则：**页面正文是入库的**（`openwiki/**/*.md`），只有运行态 `.claims/`、`.page-manifest.json`、`.last-update.json` 按具体路径忽略。这也是 `.gitignore` 里那些运行时产物规则都写具体路径、不写 `**/noctalia*` 的原因——宽规则会误伤手写配置。

**唯一例外**：`dotfiles/ghostty/config` 照旧跟踪——noctalia 只往它里面改/加一行 `theme = noctalia`，而它承载着字体、键位、shader 一大堆手写设置，换主题后变脏就正常 review 提交。

**代价**：这些被忽略的文件正是各配置 `include` 的目标。全新 clone（或 `git clean -xdf`）之后**必须先跑一次 noctalia 主题**，否则 niri / foot 报 include 缺失、umbriel 直接起不来、yazi 掉回默认主题、starship 只剩内置提示符。这只影响运行时，不影响 flake 求值——flake 源码本来就不含未跟踪/被忽略的文件，而运行时读的是软链指向的工作区。

## 一个 AGENTS.md 没记的例子：tmux 的两种落法

`modules/home/tmux.nix` 同时演示了两条路：

- `tmux.conf` 用 `builtins.readFile` 读进 store 内联进生成配置 → **必须 rebuild**，且原文件路径不再存在于运行时（改它不会生效直到 switch）。
- `.gitmux.conf` 与 `tmux-nerd-font-window-name.yml` 必须走 `xdg.configFile` 显式链接，因为 `status-right` 直接调用 `gitmux`、插件也从 `$HOME/.config/tmux/` 读自己的 yml——路径不存在时对应段落**静默变空**，不报错。

这两个文件是只读消费者，所以普通 `source` 就够，不需要 out-of-store。

反例是同一个模块里的 `dotfiles/herdr/config.toml`：Herdr 自己会改写配置，所以它走 `mkOutOfStoreSymlink` 指回工作区，改完不用 rebuild；`herdr` 包本身（`inputs.herdr.packages.${system}.default`）和 `gitmux` 一起在 `home.packages` 里。

## 相关内容

- [编辑器环境](../editors/neovim-and-emacs.md) —— nvim 整目录链的后果（lazy-lock 变脏）
- [桌面会话](../systems/desktop-session.md) —— niri 目录被 noctalia 写 include 的完整链路
- [终端栈](../systems/terminal-stack.md) —— foot / ghostty 的整目录链与重启时机
