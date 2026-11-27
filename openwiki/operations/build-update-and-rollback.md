---
type: operations
title: 构建、更新与回滚：日常操作流程
description: 从改一行配置到生效的完整路径：eval 快速回归、build 与 switch 的分工、--impure 为什么是必需的、别名里代理只覆盖客户端的原因、flake 输入的三种升级粒度（全量 / 单输入 / 只动 nixpkgs）、代际回滚的窗口，以及哪些状态 rebuild 根本管不到（rustup、npm 全局、dsh 插件、mason、noctalia 的 state 层）。
tags: [workflow, rebuild, flake-update, rollback, impure, generations]
verified:
  - by: openwiki/0.9.0
    at: 2026-11-27T03:15:15.509Z
sources:
  - id: openwiki-source-ea70eb6c045047448e446296
    resource: repo://.gitignore
  - id: openwiki-source-2538b04e5868950e38e4f957
    resource: repo://dotfiles/niri/environment.kdl
  - id: openwiki-source-89533bc9f8c3a11a60c6d844
    resource: repo://hosts/nixos-adol/default.nix
  - id: openwiki-source-e0678fb4ef3672091781cd29
    resource: repo://modules/home/devtools.nix
  - id: openwiki-source-e17953c102e012232005ab85
    resource: repo://modules/home/foot.nix
  - id: openwiki-source-805cd24fa0018678f6becb01
    resource: repo://modules/home/rime.nix
  - id: openwiki-source-225883766e192aae0df53e77
    resource: repo://modules/home/shell.nix
  - id: openwiki-source-ba9a529b0a97beedf27413e9
    resource: repo://modules/home/starship.nix
  - id: openwiki-source-2dc06d279ad2238c96b8034f
    resource: repo://scripts/nix-update.sh
generated: { by: "pi", at: "2026-11-27T03:15:15.509Z" }
---

# 构建、更新与回滚

## 三个层次的验证，按成本递增

| 动作 | 命令 | 抓什么 | 耗时 |
| --- | --- | --- | --- |
| 求值回归 | `nix eval .#nixosConfigurations.nixos-adol.config.system.build.toplevel.drvPath --impure` | 类型错误、选项名写错、模块没 import、`mkForce` 冲突、unfree/insecure 未放行 | 秒级 |
| 构建不切换 | `sudo nixos-rebuild build --flake …` | 上面全部 + 下载/编译失败（缓存未命中、hash 不对、patch 失败） | 分钟到小时 |
| 切换到系统 | `sudo nixos-rebuild switch --flake …` | 上面全部 + 激活期脚本失败（activation、tmpfiles、greeter 配置） | 加上激活那几秒 |

日常习惯：改了 `.nix` 先跑 eval（`nc` 也做这件事），通过了再 `nr`。真正需要 `nb` 的场合很少——想在不切换的情况下确认构建能过、或者想先看 `result` 里的产物。

**顺序上的一个陷阱**：`nixos-rebuild build` 也要求 `--impure`（它同样要求值这套配置），忘了会在求值阶段就失败，看起来像配置写错了。

## `--impure` 不是可选项

`hosts/nixos-adol/default.nix` 有 `networking.extraHosts = builtins.readFile /home/keith/.config/nixos/extra-hosts`——纯求值禁止读仓库外的绝对路径，所以**任何会求值这份配置的命令都必须带 `--impure`**。

- 连带含义：文件**必须存在**，否则 eval 直接失败（新机器先 `touch` 一个空的）。
- 唯一不需要的是 `nu`：它只锁输入、不求值。
- 别名已经带好了（`nr`/`nb`/`nc`），手敲时最容易漏。

## 别名与代理的作用范围

```
nr    sudo nixos-rebuild switch  --flake ~/nix-config#nixos-adol --impure   # 带代理
nb    sudo nixos-rebuild build   --flake ~/nix-config#nixos-adol --impure   # 带代理
nc    nix flake check ~/nix-config --impure                                 # 不带代理
nu    nix flake update --flake ~/nix-config                                 # 带代理、不带 sudo
nup   nix-update（脚本：只动 nixpkgs 然后 switch）                            # 带代理
nixcfg cd ~/nix-config
```

三个细节都有理由：

- **`nr`/`nb`/`nu`/`nup` 带代理，`nc` 故意不带**：前四个要抓 flake 输入（github / api.github.com），而 `nc` 在输入都已进 store 时不联网。留一条"代理没起时也能跑"的路很重要——代理端口没人监听时，带代理的命令会**直接连接失败**，不是慢慢超时。
- **代理只作用于客户端**：真正下载 store 路径的是 `nix-daemon`（systemd 拉起，不继承 shell 变量）。所以带代理的 rebuild 解决的是"输入抓不到"，不解决"包下不下来"——后者由 [substituter 配置](../mechanisms/package-sources-and-caches.md) 决定。
- **`nu` 不带 `sudo`**：它只写 `flake.lock`、抓输入、不碰 store。`nup` 这个脚本例外：它内部的 `sudo nixos-rebuild` 拿不到外层代理（**sudo 清环境**），所以脚本里那一行是"没代理的 switch"——只在 `nixpkgs` pin 已更新的情况下够用。

## 升级输入的三种粒度

| 粒度 | 命令 | 影响面 |
| --- | --- | --- |
| 全量 | `nu` | 所有输入：nixpkgs、nixpkgs-unstable、home-manager、noctalia、zen-browser、CachyOS 内核 |
| 单输入 | `nu nixpkgs`、`nu nix-cachyos-kernel` | 只动那一个 pin |
| 只动 nixpkgs + 立刻切换 | `nup` | 只有 `nixpkgs`，然后 rebuild |

注意两点：

- **`nup` 带不走内核**：CachyOS 内核是独立 input，要 `nu nix-cachyos-kernel`。它也带不走 unstable——`pkgsUnstable` 的 pin 只在不带参数的 `nu` 里移动，想控节奏就单独 `nu nixpkgs-unstable`。
- **一次提交只做一件事**：`flake.lock` 的大范围更新是独立的一次提交，别和功能改动混在一起（否则回滚功能时被迫连带回滚依赖）。

## 回滚

引导器是 systemd-boot，`configurationLimit = 10` 决定了**回滚窗口的上限**：boot 菜单里最多能看到最近 10 代，更早的连 boot entry 带 store 路径一起被删。

- 运行时回滚：重启 → boot 菜单选上一代。
- 不重启回滚：`sudo nixos-rebuild switch --rollback`（把 `/nix/var/nix/profiles/system` 指回上一代）。
- 代际列表：`nix-env --list-generations --profile /nix/var/nix/profiles/system`。

回滚只回滚**系统闭包**，不会回滚仓库外的状态（见下一节）——这是最容易误判的一点：回滚到上一代之后，rustup 装的 toolchain、docker 里的数据、noctalia 的 state 层配置**照样是新的**。

## rebuild 管不到的东西：两类问题的分界

这条分界线值得单独记住，因为排查时走错方向的代价最大。

### rebuild 能修好的

- 缺包、选项名写错、模块没 import、unfree/insecure 没放行 → 求值期报错，改完 `nr` 即可。
- `~/.config/*` 的软链方向、`home.activation` 里的播种/拷贝、`tmpfiles` 规则、greeter 的 `greeter.toml`。
- substituter 与 trusted keys（注意首次激活要手工预取一次，之后不用）。

### rebuild 修不好、必须动别的东西

| 症状 | 真正要做的 | 为什么 rebuild 没用 |
| --- | --- | --- |
| 新加的 `sessionPath`/sessionVariables 当前 shell 里没有 | 开新终端或重登会话 | HM 的 session-vars 只在登录时 source 一次，且旧会话里 `__HM_SESS_VARS_SOURCED=1` 会让新子 shell **跳过**整个脚本 |
| `niri` 的 `environment {}` 没生效 | 重开 niri 会话 | niri 只在会话启动时读环境块 |
| foot 改了配置不生效 | `pkill foot` 后重登 / 补一条 `foot --server` | foot 只在启动时读一次配置，`SIGUSR1/2` 只是切明暗色 |
| 用户组（`pcap`/`wireshark`/`docker`）没生效 | 重新登录 | 组信息在登录时由 `login`/systemd-logind 写入进程凭据 |
| 仓库里改了 noctalia 配置不生效 | 看/删 `~/.local/state/noctalia/settings.toml` | state 层优先级**高于**仓库那份只读配置；模板选择也在 state 层 |
| dsh 插件不兼容被 skip | `dsh plugin --profile web add …` | 插件装在 `$XDG_DATA_HOME/deepseek-harness/profiles/`，不在 flake 里 |
| mason 的 LSP 装不上 | 给 nvim 配代理，或改走 nixpkgs | mason 的下载由 nvim 自己发，退出即 abort |
| `cargo`/`rustc` 版本不对 | `rustup default` / `rustup toolchain` | toolchain 在 `~/.rustup`，与 `flake.lock` 无关 |
| qmd 找不到 | 检查 PATH 与 `__HM_SESS_VARS_SOURCED` | npm 全局包在 `~/.local/share/npm-global`（仓库外，不受 GC 管；`shell.nix` L31-L37 的 `sessionPath` 同时挂了 `~/.dbx/bin` 与 `~/.local/bin`） |
| rime 改了不生效 | 确认 `build/default.yaml` 被删 | 见 [dotfiles 挂载](../mechanisms/dotfiles-mounting.md) 的 mtime 一节 |

这些位置的共同点：**状态在仓库外、且不在 nix 的管理范围内**。GC 不会清它们，`git status` 看不到它们，新机器上也不会自动重建——所以换机器时必须手工初始化：

```bash
rustup-init -y --no-modify-path && rustup default stable && rustup component add rust-analyzer rustfmt clippy
```

以及 `~/.npmrc` 里的 prefix、`~/.config/emacs`（Doom 本体）、`~/.config/git/local.conf`、`~/.ai-api.zsh`、`~/.config/nixos/extra-hosts`、`~/.config/mimeapps.list`——全部**不在版本库内**。

## 全新 clone 之后的第一次

1. `touch ~/.config/nixos/extra-hosts`（否则连求值都过不了）。
2. 补齐上面那份仓库外状态清单。
3. `nr` 之后**先跑一次 noctalia 主题**：被 `.gitignore` 忽略的渲染产物（`niri/noctalia.kdl`、`foot/themes/noctalia`、`ghostty/themes/noctalia`、`yazi/theme.toml`）是各配置 `include` 的目标，缺了会报 include 缺失或掉回默认主题。
4. 装 rustup toolchain（见上）。

## 相关内容

- [flake 装配](../architecture/flake-composition.md) —— `--impure` 与 `extraHosts` 的求值契约
- [包源与二进制缓存](../mechanisms/package-sources-and-caches.md) —— 内核首次激活的手工预取边界
- [缺陷与陷阱索引](known-pitfalls.md) —— 上面那张"rebuild 修不好"的表背后的逐条记录
