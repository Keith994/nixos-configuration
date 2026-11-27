---
type: operations
title: 陷阱索引：症状、根因与定位手法
description: 按症状索引这台机器的坑：静默回退类（starship 落点、字体 family、locale）、改完不生效类（HM 会话变量、foot server、noctalia state 层、rime mtime）、求值失败类（--impure、unfree/insecure）、外部网络类（GitHub Releases、代理只作用于客户端、path-info 误报）。每条都给一条能跑的定位命令。
tags: [pitfalls, debugging, diagnostics, silent-failure, cache]
verified:
  - by: openwiki/0.9.0
    at: 2026-11-27T03:15:15.509Z
sources:
  - id: openwiki-source-ea70eb6c045047448e446296
    resource: repo://.gitignore
  - id: openwiki-source-8037e2358a2c4f9b2c722a11
    resource: repo://AGENTS.md
  - id: openwiki-source-9164e62855883ece2845cb88
    resource: repo://dotfiles/claude/statusline.sh
  - id: openwiki-source-e951c8c4170cbec7b576eca8
    resource: repo://dotfiles/cny/rate.sh
  - id: openwiki-source-069c0c0d033fdd5bd55c1fb6
    resource: repo://dotfiles/fontconfig/fonts.conf
  - id: openwiki-source-2538b04e5868950e38e4f957
    resource: repo://dotfiles/niri/environment.kdl
  - id: openwiki-source-d41bfc9b9587ddf18c81db5e
    resource: repo://dotfiles/nvim/lua/plugins/lsp.lua
  - id: openwiki-source-a45bbf6d9e8707892882f786
    resource: repo://modules/home/ai/billion-context.nix
  - id: openwiki-source-198d43897b10554b90163cd5
    resource: repo://modules/home/claude.nix
  - id: openwiki-source-e17953c102e012232005ab85
    resource: repo://modules/home/foot.nix
  - id: openwiki-source-225883766e192aae0df53e77
    resource: repo://modules/home/shell.nix
  - id: openwiki-source-ba9a529b0a97beedf27413e9
    resource: repo://modules/home/starship.nix
  - id: openwiki-source-402a71263c2a6dab489280ac
    resource: repo://modules/home/tmux.nix
  - id: openwiki-source-5aa0bdb44bb756ae47154906
    resource: repo://modules/nixos/base.nix
  - id: openwiki-source-da1a5268c1f44264b508e08e
    resource: repo://modules/nixos/compat.nix
  - id: openwiki-source-400aec73c0ef031b02a0f6dc
    resource: repo://modules/nixos/fonts.nix
  - id: openwiki-source-4b04f21450d5d6a346b6324d
    resource: repo://modules/nixos/kernel.nix
generated: { by: "pi", at: "2026-11-27T03:15:15.509Z" }
---

# 陷阱索引

按**症状**查，不按模块查。每条都尽量给一条能直接跑的定位命令——只写结论的条目在下一次排查时基本没用。

## 先做的两件事

```bash
# 这东西是 nix 装的还是手工装的？/nix/store 开头 = nix 管，其它 = 仓库外状态
readlink -f "$(command -v foo)"

# 这行配置到底从哪儿来的？
grep -rn "关键字" ~/nix-config --include=*.nix
```

这两条能挡掉一半的误判。下面按症状分类。

## A. 静默回退类：不报错，只是"不对"

这一类最贵——没有任何日志，只能靠"它应该是 X 但显示成 Y"来发现。

### A1. starship 提示符变成内置默认样式

根因：`programs.starship.configPath` 指到不存在的路径，或目标文件缺失让 `~/.config/starship.toml` 成了**悬空软链**。starship 遇到这两种情况会**静默**回退内置配置。

```bash
readlink -f ~/.config/starship.toml      # 应解析到 ~/nix-config/dotfiles/starship/starship.toml
ls -l ~/nix-config/dotfiles/starship/    # starship.toml 在？还是只有 .orig？
```

注意 `starship.toml` 本身**不在版本库内**（每次换壁纸被 noctalia 注入调色板块），手写原始版是 `starship.toml.orig`，缺失时由 `home.activation.starshipSeedConfig` 播种。

### A2. 中文/等宽字体整体变成 DejaVu

根因：`fonts.conf` 里点名的 family 在 `pkgs` 里**不存在**。family 解析不到时 serif/sans-serif/monospace 会整体 fallback 到 DejaVu，整段配置等于白写（历史事故：写过 `Liga SFMono Nerd Font`，SF Mono 是 Apple 授权字体、nixpkgs 没有）。

```bash
fc-match monospace
fc-match 'Maple Mono NF CN'
fc-match -a monospace | head -3
```

### A3. 所有 fc-match 请求都返回霞鹜文楷

根因：规则用了默认的 `qual="any"`。系统自带的 `/etc/fonts/conf.d/49-sansserif.conf` 会给任何不含 generic 的请求末尾追加一个 `binding="weak"` 的 `sans-serif`，于是显式 family 请求（`Maple Mono NF CN` / `DejaVu Sans` / `Symbols Nerd Font`）也被判成 sans-serif，再被文楷顶掉。所有规则必须 `qual="first"`，且**中文组排在拉丁组前面**。

```bash
fc-match 'DejaVu Sans'     # 返回 WenKai 就是踩了这个
fc-match 'Symbols Nerd Font'
```

### A4. 终端里中文 locale 无效

根因：`LANG=zh_CN.UTF-8` 但这个 locale 没生成。foot 会明确警告 `invalid locale, falling back to 'C.UTF-8'`，其它程序**静默**退回 `C`（排序、日期、字体 fallback 全变）。

```bash
locale -a | grep -i zh_CN
tr '\0' '\n' < /proc/<pid>/environ | grep LANG    # 看进程**真实**的 locale
```

第二行比第一行重要：`environment {}` 只对 niri 自己 spawn 的子进程生效，走 systemd/D-Bus 的进程是 `en_US`——这直接决定了 fontconfig 请求带不带 `lang=zh`。

### A5. nvim 里"往列表里加了一项"但没生效

根因：lazy 合并各插件文件的 `opts` 用 `vim.tbl_deep_extend("force")`，对**列表是按下标覆盖而不是拼接**。7 个 lang 文件各写 `ensure_installed = {...}`，实测合并后只剩 2 项，静默。必须用 `list_insert_unique`。

```bash
nvim --headless -u ~/.config/nvim/init.lua -c 'lua vim.defer_fn(function()
  local o = require("lazy.core.plugin").values(
    require("lazy.core.config").spec.plugins["nvim-lspconfig"], "opts")
  print(vim.inspect(o.ensure_installed)); vim.cmd("qa!")
end, 9000)'
```

同理 `mason-lspconfig.setup({ handlers = … })` 在 **v2 里已不再被读取**——不报错，只是死代码。

### A6. `$MASON` 这类环境变量展开成一个诡异的绝对路径

根因：mason 只在安装/卸载时才设 `vim.env.MASON`，正常启动不会设；而 `vim.fn.expand` 对未设置变量做的是**空前缀替换**，`expand("$MASON/share/jdtls")` 返回 `"/share/jdtls"`（不存在，却长得像绝对路径）。更阴的是 `expand("$NOPE")`（不带后续路径）反而返回字面量 `"$NOPE"`。

```bash
nvim --headless -c 'lua print(vim.fn.expand("$MASON/share/jdtls"))' -c q
```

正确做法是 `M.mason_root()`（`install_root_dir` → `vim.env.MASON` → `stdpath("data").."/mason"`），或对具体包用 `get_install_path()`。

### A7. tmux 的 status 栏某段空着

根因：`tmux.conf` 的 `status-right` 调 `gitmux`、插件从 `$HOME/.config/tmux/` 读自己的 yml，路径不存在时对应段落**静默变空**。

```bash
ls -l ~/.config/tmux/
```

### A8. niri / foot / umbriel / yazi 报 include 缺失、主题掉回默认

根因：被 `.gitignore` 忽略的 noctalia 渲染产物不存在（全新 clone 或 `git clean -xdf` 之后）。**不在版本库内**。

```bash
ls ~/nix-config/dotfiles/niri/noctalia.kdl
ls ~/nix-config/dotfiles/{foot,ghostty}/themes/noctalia
ls ~/nix-config/dotfiles/umbriel/noctalia.toml   # 缺了 umbriel 直接起不来
ls ~/nix-config/dotfiles/yazi/flavors/
```

修法：跑一次 noctalia 主题（[dotfiles 挂载](../mechanisms/dotfiles-mounting.md)）。

## B. 改完不生效类：配置对了，但环境没跟上

### B1. 新加的 `sessionPath` / sessionVariables 在当前 shell 里没有

根因：HM 的 session-vars 脚本只在**登录时** source 一次，而旧会话会把 `__HM_SESS_VARS_SOURCED=1` 继承给新子 shell，脚本见到它就 `return`——整个脚本被跳过。

```bash
echo "$__HM_SESS_VARS_SOURCED"                      # 有值 = 会被跳过
grep -n 'local/share/npm-global' \
  /etc/profiles/per-user/keith/etc/profile.d/hm-session-vars.sh   # 文件本身对不对
env -u __HM_SESS_VARS_SOURCED zsh -lc 'command -v qmd'            # 绕过它验证
```

解法：开新终端 / 重登会话；**GUI 程序（包括编辑器、终端模拟器）要重开进程**才会带上新环境。

### B2. foot 改了配置不变

`foot` 只在启动时读一次配置，`SIGUSR1/2` 只是切明暗色、**不是重载**。

```bash
pgrep -a foot        # 有 server 在跑就得先 pkill foot
```

### B3. niri 的 `environment {}` 没生效

只在会话启动时应用。改完必须重开会话（`niri msg action quit --skip-confirmation` 之类）。

### B4. 改了仓库的 noctalia 配置没反应

根因：运行时配置分两层，`~/.local/state/noctalia/settings.toml`（GUI/IPC 写的）优先级**高于** `~/.config/noctalia/*.toml`（仓库软链，只读）。**模板选择也在 state 层**——仓库那份 `config.toml` 里的 `builtin_ids` 只是低优先级默认值。

```bash
grep -n 'template\|builtin_ids\|community_ids' ~/.local/state/noctalia/settings.toml
ls ~/.local/state/noctalia/community-templates/
```

判断"某个模板会不会跑、会写哪些文件"，要看 state 文件 + 社区模板目录，不是看仓库。

### B5. 加进 `pcap` / `wireshark` / `docker` 组后还是没权限

组信息在**登录时**写入进程凭据，`systemctl daemon-reload` 或 rebuild 都不改当前会话。

```bash
id -nG               # 当前会话的组
getent group pcap    # 配置里的组
```

### B6. rime 改了配置但输入法还是旧的

根因：mtime 判定 + 只读软链回写失败。本仓库用 activation 拷贝规避，但仍要确认落点是**普通文件**而非软链。

```bash
ls -l ~/.local/share/fcitx5/rime/default.custom.yaml   # 必须是普通文件
ls ~/.local/share/fcitx5/rime/build/default.yaml       # 存在 = 上次已合并过
```

### B7. dsh 装了插件但没加载

两种原因，日志会直说：peerDependencies 不匹配（整包 skip），或 pnpm 11 的 `allowBuilds` 里留着占位文字 `set this to true or false`（npx 退出码 1 → dsh 判定插件操作失败，**哪怕包已装好**）。改了 bundles **必须重启**该 profile 的进程（`patchReload: live` 只管 patch 文件）。

```bash
dsh --version
grep -n allowBuilds "$XDG_DATA_HOME/deepseek-harness/profiles/web/pnpm-workspace.yaml"
```

插件装在 `$XDG_DATA_HOME/deepseek-harness/profiles/<profile>/`，**不在版本库内**、`git status` 看不到。

## C. 求值/构建失败类

### C1. 报错看着像配置写错，其实只缺 `--impure`

因为 `extraHosts` 要读仓库外的绝对路径。所有会求值这份配置的命令都要带。

```bash
ls -l ~/.config/nixos/extra-hosts        # 不存在就 touch 一个
```

### C2. `Package ‘X’ is marked as unfree` / `insecure`

unfree 白名单有**两份**（系统实例、`pkgsUnstable` 实例），放错那一边等于没放；insecure 只有一行 `permittedInsecurePackages`，且 pnpm 那条不放行会让**整个 flake 求值失败**。详见 [包源](../mechanisms/package-sources-and-caches.md)。

### C3. switch 突然要跑几小时

先看是不是把不该 follow 的 input 加了 follows，或把 `overlays.pinned` 换成了 `overlays.default`——两者都会让本应命中的缓存产物 hash 对不上，退化成本地编译（最难察觉的是内核的 Clang+ThinLTO）。

```bash
nix eval --raw --impure ~/nix-config#nixosConfigurations.nixos-adol.config.boot.kernelPackages.kernel.drvPath
```

## D. 外部世界不通类：先分清是谁在发请求

**这是本机最高频的误判来源。** 代理（10800）只对"被那个 shell 启动的进程"有效。

| 谁在发请求 | 受 shell 代理影响吗 |
| --- | --- |
| `nix flake update` / rebuild 的**输入抓取** | 是（别名里加了） |
| `nix-daemon` 下载 store 路径 | **否**（systemd 拉起，不继承 shell 变量） |
| nvim / mason 下载 | 否（除非给 nvim 自己配 `https_proxy`） |
| GUI 应用（Chrome、noctalia） | 否，各自显式指向 10800 |

### D1. mason 的 `pkg:github/...` 全部装不上

直连 GitHub Releases **超时**（实测 25s 收 0 字节）。受害者：`codelldb`、`java-debug-adapter`、`java-test`、`google-java-format`、`ruff`。而 `download.eclipse.org`、`registry.npmjs.org`、`pypi.org`、`proxy.golang.org` 直连可达。

```bash
curl -sI -m 8 https://github.com                      # 直连
curl -sI -m 8 -x http://127.0.0.1:10800 https://github.com   # 走代理
grep -o 'Package(name=[a-z0-9_-]*)' ~/.local/state/nvim/mason.log | sort | uniq -c
```

第二条命令能立刻区分"网络不通"和"配置写错"。

### D2. 内核/大包下载不走缓存

根因同上一张表：**daemon 不继承代理**，所以 substituter 必须选 daemon 能直连的那个。判断某个缓存到底谁够得到——**以 curl 的 HTTP 码为准**：

```bash
K=$(nix eval --raw --impure ~/nix-config#nixosConfigurations.nixos-adol.config.boot.kernelPackages.kernel.drvPath)
H=${K#/nix/store/}; H=${H%%-*}
curl -o /dev/null -w '%{http_code}\n' https://cache.xinux.uz/$H.narinfo
```

**别用 `nix path-info --store <cache> <path>` 判断**：它会误报"没缓存"（这里被骗过一次）。

### D3. 缓存里查不到 `modules-shrunk`

正常。那个 output 依赖本机 `rootModules`，逐机不同，任何公共缓存都不会有。但它只是 shell 后处理（挑模块 + 拷固件 + `depmod -a`），几分钟，**不是编译**。

### D4. 以为 CachyOS 官方 cache 会跟着 input 一起来

上游 flake 的 `nixConfig` **只在直接操作那个 flake 时生效**，作为 input 时不带。所以本仓库自己配了 substituter。

## E. 编辑器/工具的专属坑

| 症状 | 第一手证据在哪 | 关键判断 |
| --- | --- | --- |
| `Client jdtls quit with exit code 1` | `~/.local/state/nvim/lsp.log` 的 stderr | jar 名写死/glob 少了下划线 |
| `Client jdtls quit with exit code 13` | 同上，找 `Error reading configuration` | `-D…` 排在 `-jar` 之后 = JVM 没收到 |
| `marksman` 退出码 134 + ICU 报错 | 直接跑一次看堆栈 | nix-ld 缺 icu（已修，`compat.nix`） |
| `lsp.log` 满屏 `[ERROR]` | 看是不是 `"rpc" "<java>" "stderr"` | 那只是级别标注，**不代表失败** |
| codelldb 路径看着"已安装" | `mason-registry.get_package()` 只查 registry 有没有这个名字 | 不查装没装；且 `pcall` 只接 ok，里面 `return false` 也算真 |

jdtls 的完整两段（exit 1 / exit 13）见 [编辑器环境](../editors/neovim-and-emacs.md)。

### E1. claude-code 装了 bili 却“没生效”

| 症状 | 先看什么 | 结论 |
| --- | --- | --- |
| 装完 bili 后看不到压缩/计数，claude 本体切正常 | `ss -ltnp \| grep 18787`、`~/.claude/settings.json` 的 hooks 块 | 端口要等**下一次** claude 会话的 SessionStart hook 才拉起；没重启就看不到 |
| 升过 bili 的 `version` 之后 hook 默默失效 | `bili plugin install claude` 写的是 `node <store>/…/claude-native-bootstrap.js` | hook 里钉死了本包的 store 路径，`nr` 之后必须**重跑一次** `bili plugin install claude`，否则 nix GC 一跑就断（见 [自打包软件](../apps/custom-packaged-software.md)） |
| 反而慢、压缩提示出两次 | settings.json 的 `DISABLE_AUTO_COMPACT` | 代理压缩 + 客户端自动压缩叠了两层，必须让客户端让位（`DISABLE_AUTO_COMPACT=1`） |
| Desktop 的 Code tab 没有压缩也没有计数 | 它不走 `18787` | 上游 #2290 未修，只有 CLI 会话过代理 |
| 状态栏整条空着 | `ls -l ~/.claude/statusline.sh` 与 `jq` | 软链目标丢了可执行位、或 jq 不在 PATH（脚本会安静退出，不报错） |

bili 侧自己记的账：`~/.local/state/billion-context/bili.log` 里的 `[acp-usage] round N input=X cached=Y`，或会话内的 `acp_status` / `acp_cache` MCP 工具。

### E2. 费用显示成人民币之后的三个静默点

汇率由 `dotfiles/cny/rate.sh`（落点 `~/.local/bin/cny-rate`）统一提供，claude 状态栏和 pi 的 `cny-cost` 扩展都调它——所以问题几乎都在这一个脚本上，且**它永远 exit 0、只打印一个数字**，坏了不会报错：

| 症状 | 先看什么 | 结论 |
| --- | --- | --- |
| `¥` 数字一整天不变 | `cat ~/.cache/cny/usd-cny` | 设计如此：每天 09:00 之后**第一次**调用才后台重抓一次；想立即更新就 `rm ~/.cache/cny/usd-cny` 再调一次 |
| 汇率永远 6.75 | `curl -sSL -m 10 -o /dev/null -w '%{http_code}' https://api-docs.deepseek.com/quick_start/pricing` | 抓不到价目表、或交叉相除凑不出 ≥ 3 个 4~10 区间的比值，就一直用兜底值 6.75 |
| 想临时按别的汇率看 | — | `CNY_RATE=7.1 claude`；环境变量优先级最高，不写缓存 |
| pi 的 footer 没有 `¥` | 先 `/reload` 或重开 pi | 扩展是**会话启动时**加载的；另外 `~/.pi/agent/extensions/cny-cost.ts` 这条软链由 `modules/home/cny.nix` 管，`nr` 之前只能手建 |

顺带两个容易误判的点：`cost.total_cost_usd` 是 USD 计价的理论值（订阅下并不真扣钱）；pi 的模型目录 schema 与内置 footer 也都是 USD，**没有**货币设置项，所以两边都只能靠这层外部换算。

## F. 桌面专属的坑

截图（不依赖 grim/slurp）、屏幕共享（`no more input formats` → 改走 xdpw）、光标混用（三处字面量必须一致）、mpvpaper 的层序问题——都在 [桌面会话](../systems/desktop-session.md) 与 [屏幕共享](../systems/screen-sharing-portal.md) 里，本页不重复。

蓝外设的“卡顿/掉连/重连慢”单独说一句：先查 USB 运行时挂起，而不是先怀疑 BlueZ——

```bash
cat /sys/module/btusb/parameters/enable_autosuspend      # 应为 N
cat /sys/bus/usb/devices/*/power/control                 # 蓝外设那个应为 on
journalctl -u bluetooth -b | grep -iE 'timeout|tx timeout|resume'
```

`hci0` 整张卡消失、`command tx timeout` 都是 resume 失败的典型；修法与调优参数在 [系统基础层](../systems/system-foundation.md) 的蓝牙一节。

## G. 本 wiki 自身的坑

| 症状 | 先看什么 | 结论 |
| --- | --- | --- |
| `openwiki_begin` 只返回 `OpenWiki MCP operation failed.` | 用 node 直接调一次 `HostSessionManager.create({host:"pi"})` 的 `openwiki_begin` 就能看到真异常 | 这是 MCP 层的笼统错误，真正的堆栈被吞掉了——最常见的是 AGENTS.md 的托管标记数量不对 |
| `Cannot update AGENTS.md because its OpenWiki managed markers are malformed or duplicated` | `grep -c 'OPENWIKI:START' AGENTS.md` 与 `grep -c 'OPENWIKI:END' AGENTS.md` | 两个标记各只能出现**一次**；在正文里把完整标记写进反引号也会被当成真的，必须写成 `OPENWIKI…END` 这种断开的写法 |
| 跑完 update 发现 `### 本仓库的具体做法` 没了 | `git diff AGENTS.md` | `openwiki_finish` 会用上游通用说明整段重写 `<!-- OPENWIKI:START -->` 到 `END` 之间的内容 |

同理，提交 openwiki 改动之前先 `git diff` 看一遍 `AGENTS.md`：这个文件被工具和人工同时改，是最容易黙黙丢内容的地方。

## 相关内容

- [构建、更新与回滚](build-update-and-rollback.md) —— "rebuild 能修好 / 修不好"的总表
- [包源与二进制缓存](../mechanisms/package-sources-and-caches.md) —— substituter 与 unstable 的完整规则
- [dotfiles 挂载机制](../mechanisms/dotfiles-mounting.md) —— rime mtime 与写回型消费者的原理
