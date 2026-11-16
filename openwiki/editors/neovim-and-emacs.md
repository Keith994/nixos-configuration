---
type: system
title: 编辑器环境：Neovim 与 Emacs
description: 两套编辑器的接线方式与真实状态——nvim 是系统包 + 仓库外置配置的双层结构，插件按"一插件一文件 / 一语言一文件"拆分并以 list_insert_unique 合并列表；mason v2 的语义变化如何使 handlers 成为死代码；jdtls 为什么走 nixpkgs；rust 工具链为何依赖 CLI 层的 PATH 布置。Emacs 侧是 Doom 布局，但用户配置当前未部署。
tags: [nvim, emacs, doom, lsp, mason, jdtls, rustup, symlink]
verified:
  - by: openwiki/0.9.0
    at: 2026-11-12T06:28:46.688Z
sources:
  - id: openwiki-source-ea70eb6c045047448e446296
    resource: repo://.gitignore
  - id: openwiki-source-f0b90c06970a00d5137d8173
    resource: repo://dotfiles/emacs/AGENTS.md
  - id: openwiki-source-21c0409644388cb549392f6c
    resource: repo://dotfiles/emacs/init.el
  - id: openwiki-source-ac875ece8c6b2fdadea611c5
    resource: repo://dotfiles/niri/keys.kdl
  - id: openwiki-source-483738338f486a1f6ea1136e
    resource: repo://dotfiles/niri/startup.kdl
  - id: openwiki-source-d41bfc9b9587ddf18c81db5e
    resource: repo://dotfiles/nvim/lua/plugins/lsp.lua
  - id: openwiki-source-7946b4a5c82ff7ba71ad72d2
    resource: repo://dotfiles/nvim/lua/util/init.lua
  - id: openwiki-source-9a566fdf05a77e44bcb80840
    resource: repo://modules/home/apps.nix
  - id: openwiki-source-e0678fb4ef3672091781cd29
    resource: repo://modules/home/devtools.nix
  - id: openwiki-source-b3cd1565d6fcc0ff480ce13e
    resource: repo://modules/home/nvim.nix
  - id: openwiki-source-5aa0bdb44bb756ae47154906
    resource: repo://modules/nixos/base.nix
generated: { by: "pi", at: "2026-11-12T06:28:46.688Z" }
---

# 编辑器环境

## 现状一句话

**nvim 是主力，且完全接入**；**Emacs 装了、niri 里也有键位，但它的用户配置（Doom 的 `~/.doom.d`）在本机根本不存在**。这两件事必须分开看，否则会误以为 `dotfiles/emacs/` 正在生效。

## Neovim：双层结构

配置由**两个互不重叠的层**共同决定，这是本仓库最容易看错的一处：

| 层 | 位置 | 管什么 |
| --- | --- | --- |
| 系统层 | `modules/nixos/base.nix` 的 `neovim` | **包本体**（因此 `nvim` 在 `/run/current-system/sw/bin/nvim`） |
| 用户层 | `modules/home/nvim.nix` | `EDITOR`/`VISUAL`、`vi`/`vim` 别名、编译依赖、`~/.config/nvim` 软链 |
| 配置内容 | `dotfiles/nvim/`（仓库内，自带 AGENTS.md） | lazy.nvim、插件、LSP、语言 |

为什么包在系统层而配置在用户层：`git` 与 `neovim` 一起放在 `environment.systemPackages`，是为了"无论当前是哪个用户、home profile 有没有登录，系统里都有可用的 git 与编辑器"——这是基线可用性，不是应用安装。

### 软链方向决定了迭代成本

`modules/home/nvim.nix` 把 `~/.config/nvim` 指向 `~/nix-config/dotfiles/nvim`（`mkOutOfStoreSymlink`，整目录）。后果：

- **改 Lua 立刻生效，不需要 rebuild**，也不需要 `home-manager switch`。
- 反过来，nvim 自己写的东西会直接落进仓库：`lazy-lock.json`（插件版本锁）在 `:Lazy update` 之后变脏、`generated.lua`（颜色）会被主题插件重写。这些**照旧跟踪**，提交前 review 一下就行——它们承载的是"下次 clone 时装什么版本"。
- 例外：`lua/plugins/dbs_url/`（数据库连接明文）被仓库根的 `.gitignore` 按路径挡掉，**不在版本库内**。

### 插件结构：一插件一文件、一语言一文件

`lua/plugins/*.lua` 有 27 个文件（`lsp.lua`、`treesitter.lua`、`nvim-dap.lua`、`blink-cmp.lua`、`theme.lua`…），`lua/plugins/lang/*.lua` 有 12 个（gopls/java/json/lua_ls/markdown/nix/nushell/python/rust/sonar-lint/vue/xml）。每个文件 return 一份 lazy.nvim spec，靠 lazy 自动合并。

**合并的陷阱在数组上**：lazy 用 `vim.tbl_deep_extend("force")` 合并各文件的 `opts`，而它对**列表是按下标覆盖、不是拼接**。多个 lang 文件各写 `ensure_installed = { ... }` 的结果是"下标 1 被 A 抢、下标 2 被 B 抢"，最后只剩两项——而且是静默的，没有任何报错。所以跨文件往同一个列表里加东西必须用 `lua/util/init.lua` 的 `M.list_insert_unique(dst, src)`，它按值去重后追加。这是本仓库 nvim 配置的一条硬规则，细节（含如何用一个 headless 命令把合并后的 opts 打出来）写在 `dotfiles/nvim/AGENTS.md` 里。

### mason 已经是 v2，handlers 是死代码

`lua/plugins/lsp.lua` 里有两处看起来"做了事"、实际没做的配置，值得记住：

- `mason-lspconfig.setup({ ... })` 传 `handlers` —— **v2 不再读它**。连带后果是各 lang 文件里 `opts.servers` 的 per-server 设置至今全部无效（`gopls.lua` 甚至没有 `vim.lsp.enable`，所以 gopls 一直是空转）。v2 的等价物是 `vim.lsp.config(name, server)` + `vim.lsp.enable(name)`；要不要把那批设置接回来是**一件独立的事**，会同时改变 gopls / lua_ls / basedpyright / ruff / jsonls / nil_ls 的行为。
- v2 的 `automatic_enable` 默认是 `true`，会对每个已装包调 `vim.lsp.enable()`。所以必须写 `automatic_enable = { exclude = { "jdtls" } }`——jdtls 由 `nvim-jdtls` 用自定义 cmd 拉起（要塞 `-Xmx`、lombok agent、debug bundle），让 mason-lspconfig 再 enable 一次会**同时起两个 client 互相踩**。
- `mason-lspconfig` 的 `ensure_installed` 刻意留空：它要的是 **lspconfig server 名**，而 `opts.ensure_installed` 里是 **mason 包名**，两个命名空间不同；安装统一交给 `mason-tool-installer`。

mason 的安装目录在 `~/.local/state/nvim/mason`——**不在版本库内**，也不受 nix 管，属于纯运行时状态（`mason.log` 就躺在它旁边，排查安装失败时第一手材料）。

### jdtls：主路径 nixpkgs，mason 只当兜底

`lang/java.lua` 按 `$JDTLS_HOME` → 从 PATH 反推 → mason 目录 的顺序找本体。`$JDTLS_HOME` 由 `modules/home/devtools.nix` 给（`${jdt-language-server}/share/java/jdtls`），所以正常路径是 nixpkgs 那份。

为什么不用 mason 作主路径：mason 的安装会被**nvim 退出打断**（`Installation was aborted`），51MB 基本不可能在一次会话里下完；nix 归 nix-daemon 管，可续传、跨多次 switch 累积。代价是 nixpkgs 那份**不带 lombok.jar**（上游 tarball 就没有），需要 lombok 注解支持就得把 mason 排到前面。

两类失败症状完全不同，别混：

- `quit with exit code 1` + `Unable to access jarfile .../org.eclipse.equinox.launcher.jar` → launcher jar 名写死且写错（eclipse 官方 tarball 里只有带版本号的名字，且 glob 必须写 `launcher_*`——下划线是关键，否则会把 `launcher.gtk.linux.*` 那几个平台 fragment 一起捞进来）。
- `quit with exit code 13` + `Error reading configuration: ~/.eclipse/<hash>/.../.fileTableLock (Permission denied)` → equinox 起不来，两个独立成因：`-D…` 是 **JVM 属性、必须排在 `-jar` 之前**（用 `vim.list_extend` 追加到末尾等于没传）；以及不要用 equinox 默认的 `~/.eclipse/<hash>/configuration` 当实例配置区（nixpkgs 的 `bin/jdtls` 包装脚本和 nvim-jdtls 会算出同一个 hash 抢同一把锁），要改成级联配置 + 每项目自己的可写 `-configuration`。

另外 `lsp.log` 会把 java 的 stderr 一律记成 `[ERROR]`，那只是 nvim 的日志级别，**不代表失败**；判断死活看 `quit with exit code`。

### rust 工具链不在 nvim 里

`rust-analyzer` / `rustfmt` / `clippy` 都不是 nix 包、也不是 mason 包，而是 rustup 的 **component**，靠 `home.sessionPath` 把 `~/.cargo/bin` 前插进 PATH 才能被 `rustaceanvim` 和 `conform` 找到。所以"nvim 的 Rust 支持"实际上依赖 [CLI 工具分组](../apps/cli-tool-groups.md) 里那条 PATH 布置；`~/.rustup` 是仓库外、不受 nix GC 管的几个 GB。

`nvim.nix` 自己只装 `gcc` / `gnumake` / `unzip`（treesitter 现场编译、`clangd` 之类要编译器）+ `ripgrep` / `fd` / `curl` / `wget`（telescope 与远程拉取的依赖）。

## Emacs：装了，但 Doom 的用户配置没落地

`modules/home/apps.nix` 只做了两件事：装 `pkgsUnstable.emacs-pgtk`，以及注释说明"它同时提供 emacsclient，供 niri 的编辑器快捷键调用"。Emacs 侧的所有接线都在 `dotfiles/niri/`：

- `startup.kdl`：`spawn-at-startup "emacs --daemon"` —— 先起 daemon，后面所有 emacsclient 都复用这一个进程。
- `keys.kdl`：`Mod+N` → `emacsclient --alternate-editor= --create-frame`（`--alternate-editor=` 留空表示"没 daemon 就直接失败"，而不是退回去起一个前台 `emacs` 把终端占住）。
- `keys.kdl`：`Mod+Shift+E` → `doom +everywhere`。

**关键事实**：`dotfiles/emacs/` 是 **Doom Emacs 的 `~/.doom.d`** 内容（`init.el` 里是 `doom!` 模块声明，14 个文件，含自己的 AGENTS.md），但本机 `~/.doom.d` **不存在**，仓库里也没有任何 nix 代码把它链过去——`grep -rn emacs --include=*.nix` 只命中 `apps.nix` 那行包和 `shell.nix` 的 `defaultKeymap = "emacs"`。也就是说**这套 Doom 配置当前既未部署也未生效**。

而 `~/.config/emacs` 是仓库外手工装的 **Doom Emacs 本体**（git clone，版本 2.2.4，带 `bin/doom`、`profiles/`、`.git`），不归 nix 管、不受 GC 管，也不在版本库内。

由此产生一个现成的缺口：`Mod+Shift+E` 依赖 PATH 上有 `doom`，而 `doom` 在 `~/.config/emacs/bin/`（不在 PATH 上，profile 里只有 `emacs`/`emacsclient`）。这条键位按下去会 command not found。`Mod+N` 那条没有这个前提，只要 daemon 起来了就能用。

要把 Doom 配置真正接进来，需要两件事：把 `~/.doom.d` 链到 `dotfiles/emacs`（并接受 Doom 会往这个目录写 `custom.el` 与编译缓存——整目录软链后这些脏文件直接落进仓库，和 niri/ghostty 是同一笔代价），以及把 `doom` 放进 PATH。做之前先想清楚：Doom 的包管理（`doom sync` 拉 melpa）与 nix 的"声明式还原"是两套世界观，接进来之后 `doom sync` 的产物依然是仓库外的状态。

## 两份 AGENTS.md

`dotfiles/nvim/AGENTS.md`（263 行）与 `dotfiles/emacs/AGENTS.md` 各自描述其内部结构，本页只讲**与仓库其余部分的交界**（软链、PATH、包来源、mason 语义）。改 nvim 的具体插件配置时以那份为准。

## 相关内容

- [dotfiles 的挂载方式](../mechanisms/dotfiles-mounting.md) —— 整目录软链的通用代价
- [命令行工具分组](../apps/cli-tool-groups.md) —— jdtls / rustup / JDK 从哪儿来
- [陷阱索引](../operations/known-pitfalls.md) —— jdtls exit 1/13、mason 的 GitHub 不通、list_insert_unique
