---
type: index
title: 快速上手：改配置前的地图
description: 按「我想改 X」路由到具体文件与命令：重建与否的判定、包加在哪一层、dotfiles 落在哪、新模块去哪注册、跨文件一致性约束清单。只做路由，机制细节链到专题页。
tags: [quickstart, routing, rebuild, entrypoints]
verified:
  - by: openwiki/0.9.0
    at: 2026-11-12T06:28:46.688Z
sources:
  - id: openwiki-source-3eda5d2b85501c78fc0ba02d
    resource: repo://flake.nix
  - id: openwiki-source-4c56e28241352ee8585b7bf2
    resource: repo://home/keith/default.nix
  - id: openwiki-source-89533bc9f8c3a11a60c6d844
    resource: repo://hosts/nixos-adol/default.nix
  - id: openwiki-source-e0678fb4ef3672091781cd29
    resource: repo://modules/home/devtools.nix
  - id: openwiki-source-225883766e192aae0df53e77
    resource: repo://modules/home/shell.nix
  - id: openwiki-source-ba9a529b0a97beedf27413e9
    resource: repo://modules/home/starship.nix
  - id: openwiki-source-2e2c2cc009fae34a231103b3
    resource: repo://modules/nixos/greetd.nix
generated: { by: "pi", at: "2026-11-12T06:28:46.688Z" }
---

# 快速上手

本页只回答"改这个该动哪个文件、改完要不要重建"。机制解释在链接的专题页里。

## 一、第一问：改完要不要 rebuild

<!-- openwiki: broken internal link [../mechanisms/dotfiles-mounting.md] file "../mechanisms/dotfiles-mounting.md" does not exist. Fix the href or restore the target, then delete this comment. -->
**判定的唯一依据是这个文件是怎么进到 `~/.config` 的**（详见 [dotfiles 挂载](../mechanisms/dotfiles-mounting.md)）。

| 目标 | 落地方式 | rebuild？ | 生效时机 |
| --- | --- | --- | --- |
| `dotfiles/nvim/` | out-of-store 整目录软链 | **否** | 保存即生效（Lua 立刻被读） |
| `dotfiles/niri/` | out-of-store 整目录软链 | **否** | niri 自己重载 |
| `dotfiles/yazi/` | out-of-store 整目录软链 | **否** | 保存即生效 |
| `dotfiles/ghostty/` | out-of-store 整目录软链 | **否** | 新开窗口 |
| `dotfiles/foot/` | out-of-store 整目录软链 | **否** | **要重启 foot server**（`SIGUSR1/2` 只切颜色） |
| `dotfiles/mpv/mpv.conf`、`input.conf` | out-of-store **单文件**软链 | **否** | 下次打开 |
| `dotfiles/starship/starship.toml.orig` | 播种到 out-of-store 软链目标 | **否** | 新 shell |
| `dotfiles/fontconfig/fonts.conf` | `xdg.configFile` 普通 source | **是** | rebuild 后 |
| `dotfiles/noctalia/config.toml` | `programs.noctalia.settings`（构建期 validate） | **是** | rebuild 后 |
| `dotfiles/tmux/tmux.conf` | 构建期 `builtins.readFile` | **是** | rebuild 后 |
| `dotfiles/rime/` | activation 里 install 可写副本 | **是** | rebuild 后（还要重新部署） |
| 任何 `.nix` 文件 | 求值期读 | **是** | rebuild 后 |

`mkOutOfStoreSymlink` 把**绝对路径** `${home.homeDirectory}/nix-config/dotfiles/...` 写死，所以**仓库必须留在 `~/nix-config`**；搬目录要同步改 `modules/home/` 下的 `nvim.nix`、`ghostty.nix`、`foot.nix`、`media.nix`、`niri.nix`、`yazi.nix`、`starship.nix`。

## 二、第二问：命令

| 想干 | 命令 | 备注 |
| --- | --- | --- |
| 应用配置 | `sudo nixos-rebuild switch --flake ~/nix-config#nixos-adol --impure` | 别名 `nr`（带代理） |
| 只构建 | `... build ...` | 别名 `nb` |
| 全量检查 | `nix flake check ~/nix-config --impure` | 别名 `nc`（**不带**代理） |
| 更新全部输入 | `nix flake update --flake ~/nix-config` | 别名 `nu`（不用 sudo） |
| 只更新内核 | `nu nix-cachyos-kernel` | |
| 最快的求值回归 | `nix eval .#nixosConfigurations.nixos-adol.config.system.build.toplevel.drvPath --impure` | 能抓绝大多数类型/选项/import 错 |
| 格式化 | `nixfmt <file.nix>` | 2 空格缩进 |

**`--impure` 不是可选的**：`hosts/nixos-adol/default.nix` 要 `builtins.readFile /home/keith/.config/nixos/extra-hosts`（仓库外文件，不在版本库内），纯求值禁止读绝对路径。文件不存在同样 eval 失败——新机器先 `touch ~/.config/nixos/extra-hosts`。

<!-- openwiki: broken internal link [../systems/terminal-stack.md] file "../systems/terminal-stack.md" does not exist. Fix the href or restore the target, then delete this comment. -->
<!-- openwiki: broken internal link [../operations/build-update-and-rollback.md] file "../operations/build-update-and-rollback.md" does not exist. Fix the href or restore the target, then delete this comment. -->
`nr`/`nb`/`nu` 带代理、`nc` 不带的原因见 [终端栈](../systems/terminal-stack.md)。完整流程与回滚见 [构建与回滚](../operations/build-update-and-rollback.md)。

## 三、第三问：包加在哪一层

| 情况 | 放哪 | 例子 |
| --- | --- | --- |
| 有 `programs.*` 模块 | 用模块 | `programs.ghostty`、`programs.yazi`、`programs.k9s` |
| 只需要系统级可用（含 greeter 用户） | `environment.systemPackages` | 字体、图标、光标 |
| 普通用户工具 | `home.packages` | `helm`/`kubectl`（HM 无模块）、`satty` |
| 需要 setcap / 用户组 | 系统层 wrapper | `packet-capture.nix` 的 tcpdump / wireshark |
| 需要 `pkgsUnstable` | 模块里收 `pkgsUnstable` 参数 | wechat、gui-for-singbox、pi、ghostty、emacs |
| unfree | 同时改白名单 | `base.nix` 的 `allowUnfreePredicate`；`pkgsUnstable` 侧在 `flake.nix` |
| insecure | `nixpkgs.config.permittedInsecurePackages` | `pnpm-10.34.0` |

<!-- openwiki: broken internal link [../mechanisms/package-sources-and-caches.md] file "../mechanisms/package-sources-and-caches.md" does not exist. Fix the href or restore the target, then delete this comment. -->
`pkgsUnstable` 的来源与代价见 [包来源与缓存](../mechanisms/package-sources-and-caches.md)。

## 四、第四问：新文件/新模块要去哪登记

| 加的是什么 | 登记位置 |
| --- | --- |
| 新系统模块 `modules/nixos/x.nix` | `hosts/nixos-adol/default.nix#L4-L23` 的 `imports` 列表 |
| 新用户模块 `modules/home/x.nix` | `home/keith/default.nix#L4-L34` 的 `imports` 列表 |
| 新 flake input | `flake.nix#L4-L48`，并按需在 `outputs` 里接线 |
| 手工脚本 | `scripts/` + `modules/home/shell.nix#L19` 的 `home.file` 软链 |
| 常驻服务 | `deploy/<name>/docker-compose.yml` + `scripts/<name>.sh`（**不写 `services.*`**） |
| 新的仓库外密钥文件 | 补 `.gitignore`，并在用它的地方 `source`/`readFile` |

**Nix 不会自动发现新文件**——忘了登记的表现是"文件写了但毫无反应"。

## 五、第五问：这个值还有别的地方写死吗

<!-- openwiki: broken internal link [../operations/known-pitfalls.md] file "../operations/known-pitfalls.md" does not exist. Fix the href or restore the target, then delete this comment. -->
改下面这些**跨文件一致性约束**时，必须一次改全（清单见 [陷阱索引](../operations/known-pitfalls.md)）：

| 值 | 出现的地方 |
| --- | --- |
| 光标主题 `Bibata-Modern-Ice` / 尺寸 24 | `modules/nixos/icons.nix`、`modules/nixos/greetd.nix`、`dotfiles/niri/environment.kdl`、`dotfiles/niri/config.kdl` |
| 代理端口 10800 | `modules/home/shell.nix`、`modules/home/noctalia.nix`、`dotfiles/niri/environment.kdl` 注释 |
| 仓库路径 `~/nix-config` | 所有 `mkOutOfStoreSymlink`、`modules/home/dbeaver-ee.nix` 的 agentJar、`scripts/nix-update.sh` |
| starship 配置落点 | `modules/home/starship.nix` 的 `configPath` 与 `xdg.configFile` |
| Java 版本 | `modules/home/devtools.nix` 的 `javaJdk` + `home.path` 只能有一个 JDK |

## 六、第六问：哪些东西不在版本库里

改完 `git status` 干净不代表配置全在仓库里。下面这些是**运行时状态或仓库外文件**，clone 到新机器必须另外准备：

| 类别 | 具体 | 后果 |
| --- | --- | --- |
| 仓库外密钥 | `~/.ai-api.zsh`、`~/.config/git/local.conf`、`~/.config/nixos/extra-hosts` | eval 失败 / 身份缺失 / 内网域名不解析 |
| noctalia 渲染物 | `dotfiles/niri/noctalia.kdl`、`dotfiles/foot/themes/noctalia`、`dotfiles/ghostty/themes/noctalia`、`dotfiles/yazi/theme.toml`、`dotfiles/yazi/flavors/noctalia.yazi/` | include 缺失 → niri/foot 报错 |
| noctalia 运行态 | `dotfiles/starship/starship.toml`（原始版是 `.orig`） | 悬空软链 → starship 静默回退 |
| noctalia state 层 | `~/.local/state/noctalia/settings.toml`（优先级高于仓库配置） | 改了仓库配置不生效 |
| npm 全局包 | `~/.local/share/npm-global/`（prefix 在 `~/.npmrc`） | qmd 不存在 |
| dsh 插件/配置 | `$XDG_DATA_HOME/deepseek-harness/profiles/<profile>/` | 插件全丢 |
| rust 工具链 | `~/.rustup`（`rustup default stable`） | 无 rustc |
| 手工 mime 默认 | `~/.config/mimeapps.list` | 图片默认打开方式变了 |

## 七、症状 → 先看哪页

| 症状 | 去哪 |
| --- | --- |
<!-- openwiki: broken internal link [../operations/known-pitfalls.md] file "../operations/known-pitfalls.md" does not exist. Fix the href or restore the target, then delete this comment. -->
<!-- openwiki: broken internal link [../mechanisms/dotfiles-mounting.md] file "../mechanisms/dotfiles-mounting.md" does not exist. Fix the href or restore the target, then delete this comment. -->
| 改了配置没反应 | [陷阱索引](../operations/known-pitfalls.md) 第 1 条 + [dotfiles 挂载](../mechanisms/dotfiles-mounting.md) |
<!-- openwiki: broken internal link [../systems/terminal-stack.md] file "../systems/terminal-stack.md" does not exist. Fix the href or restore the target, then delete this comment. -->
| 命令找不到 / PATH 不对 | [终端栈](../systems/terminal-stack.md) 的 `__HM_SESS_VARS_SOURCED` 一节 |
<!-- openwiki: broken internal link [../mechanisms/package-sources-and-caches.md] file "../mechanisms/package-sources-and-caches.md" does not exist. Fix the href or restore the target, then delete this comment. -->
| rebuild 卡在下载/编译 | [包来源与缓存](../mechanisms/package-sources-and-caches.md) |
<!-- openwiki: broken internal link [../systems/desktop-session.md] file "../systems/desktop-session.md" does not exist. Fix the href or restore the target, then delete this comment. -->
| 中文输入打不进去 | [桌面会话](../systems/desktop-session.md) |
<!-- openwiki: broken internal link [../systems/screen-sharing-portal.md] file "../systems/screen-sharing-portal.md" does not exist. Fix the href or restore the target, then delete this comment. -->
| 屏幕共享黑屏 | [屏幕分享与 portal](../systems/screen-sharing-portal.md) |
<!-- openwiki: broken internal link [../editors/neovim-and-emacs.md] file "../editors/neovim-and-emacs.md" does not exist. Fix the href or restore the target, then delete this comment. -->
| nvim 的 LSP 起不来 | [nvim 与 emacs](../editors/neovim-and-emacs.md) |
<!-- openwiki: broken internal link [../systems/system-foundation.md] file "../systems/system-foundation.md" does not exist. Fix the href or restore the target, then delete this comment. -->
<!-- openwiki: broken internal link [../systems/desktop-session.md] file "../systems/desktop-session.md" does not exist. Fix the href or restore the target, then delete this comment. -->
| 桌面/登录/光标/托盘异常 | [系统底座](../systems/system-foundation.md) 与 [桌面会话](../systems/desktop-session.md) |
<!-- openwiki: broken internal link [../systems/terminal-stack.md] file "../systems/terminal-stack.md" does not exist. Fix the href or restore the target, then delete this comment. -->
<!-- openwiki: broken internal link [../mechanisms/package-sources-and-caches.md] file "../mechanisms/package-sources-and-caches.md" does not exist. Fix the href or restore the target, then delete this comment. -->
| 代理相关（nix 抓不到输入、GUI 连不上） | [终端栈](../systems/terminal-stack.md) + [包来源与缓存](../mechanisms/package-sources-and-caches.md) |

## 相关内容

<!-- openwiki: broken internal link [../architecture/flake-composition.md] file "../architecture/flake-composition.md" does not exist. Fix the href or restore the target, then delete this comment. -->
- [flake 组成](../architecture/flake-composition.md) —— input 为什么不 follows、`pkgsUnstable` 怎么传
<!-- openwiki: broken internal link [../architecture/host-configuration.md] file "../architecture/host-configuration.md" does not exist. Fix the href or restore the target, then delete this comment. -->
- [主机配置](../architecture/host-configuration.md) —— imports 全表与 `extraHosts` 的 `--impure` 约束
<!-- openwiki: broken internal link [../operations/build-update-and-rollback.md] file "../operations/build-update-and-rollback.md" does not exist. Fix the href or restore the target, then delete this comment. -->
- [构建与回滚](../operations/build-update-and-rollback.md) —— 完整验证链
<!-- openwiki: broken internal link [../operations/known-pitfalls.md] file "../operations/known-pitfalls.md" does not exist. Fix the href or restore the target, then delete this comment. -->
- [陷阱索引](../operations/known-pitfalls.md) —— 27 条踩坑记录
