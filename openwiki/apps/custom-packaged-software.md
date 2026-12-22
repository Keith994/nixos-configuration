---
type: packaging-casebook
title: 自打包软件：DBeaver EE、SqlKit 与 npm 系工具
description: 仓库里六个自己写 derivation 的案例——为什么不用 nixpkgs 的现成包、每个包的坑在哪、升级时要同步改什么，以及它们共同暴露的"仓库外状态"边界。
tags: [packaging, derivation, npm, appimage, dbeaver, dsh, antigravity, flat-binary, upgrade]
verified:
  - by: openwiki/0.9.0
    at: 2026-12-22T03:54:26.146Z
sources:
  - id: openwiki-source-7fc8326d21bddf07e34b3ad9
    resource: repo://dotfiles/dsh/agent-rules.md
  - id: openwiki-source-7915fc380c7e748aa0826274
    resource: repo://modules/home/ai/antigravity-cli.nix
  - id: openwiki-source-a45bbf6d9e8707892882f786
    resource: repo://modules/home/ai/billion-context.nix
  - id: openwiki-source-7634f7486c5683219488bcd5
    resource: repo://modules/home/ai/deepseek-harness.nix
  - id: openwiki-source-359972deb8d5a800b58ab1b6
    resource: repo://modules/home/ai/pi.nix
  - id: openwiki-source-198d43897b10554b90163cd5
    resource: repo://modules/home/claude.nix
  - id: openwiki-source-51b197f1f35177c36ca70273
    resource: repo://modules/home/dbeaver-ee.nix
  - id: openwiki-source-57b5c2dd7cb85d29cc3ee829
    resource: repo://modules/home/sqlkit.nix
  - id: openwiki-source-5aa0bdb44bb756ae47154906
    resource: repo://modules/nixos/base.nix
generated: { by: "opencode", at: "2026-12-22T03:54:26.146Z" }
---

# 自打包软件：六个案例

这一层不是"顺手学 Nix 打包"，而是**nixpkgs 里真的没有、或者现成的那个不能用**。六个案例的共性比差异更值得记：每一个都把一部分真实状态留在了仓库外，而仓库里 pin 的只是"能复现出同样二进制的那几个字面量"。

## 案例一：DBeaver Enterprise Edition（`modules/home/dbeaver-ee.nix`）

### 为什么不用 `pkgs.dbeaver-bin`

那个包写死了 Community 版：`url = github.com/dbeaver/dbeaver/releases/.../dbeaver-ce-${version}-linux-x86_64.tar.gz`。CE 与 EE 是两个不同发行物——EE 不在 GitHub releases 上，走 `downloads.dbeaver.net/enterprise/<ver>/`；而且 `dbeaver-bin` 当时锁 26.2.0，这里要的是 26.1。所以只能自起一个 derivation，但 `installPhase` 整体照抄 `dbeaver-bin` 那套已经验证过的写法（substitute desktop、删 `jre/`、autoPatchelf）。

### 三个容易踩空的约定

- **版本只有 `.0` 可选**：EE 归档每个 minor 只留 `26.0.0`/`26.1.0`/`26.2.0`，没有 CE 那边的 `26.1.1…26.1.5`。26.x 起 tarball 命名也从 `linux.gtk.x86_64` 改成 `linux-x86_64`。
- **hash 取自官方 checksum 目录**（`https://downloads.dbeaver.net/enterprise/<ver>/checksum/*.sha256`），不是"我自己算完就信"。
- **取带 JRE 的 tarball，但把 `jre/` 删掉**换用 `pkgs.openjdk21`：自带 JRE 是上游编好的第三方二进制，白占 store 又拿不到安全更新；`dbeaver.ini` 的 `-Dosgi.requiredJavaVersion=21` 正好满足，而 26.x 的袖珍 JRE 还缺 `java.instrument` 模块，换完整 JDK 后 `-javaagent` 才能用。

### agentJar 的绝对路径耦合（升级时最容易忘）

```nix
agentJar = "/home/keith/nix-config/dotfiles/dbagent-261.jar";
```

dbeaver-agent 26.1 的补丁构建产物放在 `dotfiles/` 里、**已入库**（9.6 MB fat jar，带 `Premain-Class`）。必须用 fat jar 而不是同目录的瘦 jar，否则启动报 `Failed to find Premain-Class manifest attribute`。上游 `dbeaver.ini` 要求 `-javaagent:` 与 `-Xbootclasspath/a:` **两条都加**（后者让 agent 的类对 bootstrap classloader 可见）。

这条路径被硬编码进 store 的原因：store 只读，改不了包里的 ini，所以 installPhase 里 `cp -r --no-preserve=all` 拷一份可写副本再追加两行；而 ini **没有变量展开**，相对路径按 dbeaver 二进制所在目录解析，所以只能写绝对路径。于是**重新 `mvn package` 若换了文件名或位置，必须同步改这一行并 rebuild**。

两个 ini 层面的坑：
- `-vmargs` 必须是 ini 的**最后一段**，它后面的行全归 JVM；agent 参数只能追加在文件末尾，放前面会被 equinox 当成启动器参数吃掉。
- `-javaagent:` / `-Xbootclasspath/a:` 冒号后**不能有空格**，路径必须绝对。

### install 阶段的两个机械细节

- `cp --no-preserve=all` 会把 `dbeaver` 二进制的可执行位也去掉（源文件是 444），`makeWrapper` 的 `assertExecutable` 会因此报错，所以要补 `chmod +x`。
- `libsecret` 必须进 `buildInputs`：DBeaver 通过 JNA 加载 `libsecret-1.so` 做 Linux keyring，不放进 `LD_LIBRARY_PATH` 就在启动时抛 `Unable to load library 'secret-1'` 并中断 platform init。
- desktop 文件里写的是 FHS 路径（`/usr/share/dbeaver-ee/...`、`Path=/usr/share/dbeaver-ee/`），必须 substitute 掉——`Path` 留着会让 `systemd-run` 起不来。

### 什么不进仓库

EE 是付费闭源产品（`license = licenses.unfree`，放行在 `modules/nixos/base.nix` 的 `allowUnfreePredicate`），license key 要在 GUI 里填或拷到 `~/.local/share/DBeaverData/workspace6/general/.dbeaver-dr/`——**仓库外**，且刻意不入库。

**升级要一起改**：`version`、`url`（注意 tarball 命名规则）、`hash`、`agentJar` 路径。

## 案例二：SqlKit（`modules/home/sqlkit.nix`）

nixpkgs 里没有（`nix eval nixpkgs#sqlkit` → `Did you mean mlkit/polkit/seqkit…`）。上游每个 release 发 rpm / deb / AppImage / dmg / exe 五种，这里选 **deb**：它是纯 `usr/bin/sqlkit` + desktop + 三个 png，共 17 个文件，`dpkg-deb -x` 解一层就完事；AppImage 反而更麻烦（FUSE 或 `--appimage-extract` 再猜目录）。

三个点：

- **没有官方校验和**：GitHub Releases 只给同名的 `.sig`（Tauri updater 的 minisign 签名），验它要上游公钥而 release 页没公布，所以以 sha256 pin 为准。
- **`openssl` 必须进 `buildInputs`**，不能只靠 wrapper 的 `LD_LIBRARY_PATH`：主程序动态链接 `libssl.so.3`/`libcrypto.so.3`，而 autoPatchelf 在本仓库的 nixpkgs 下找不到它们（构建日志里是 `not found`）。列进 `buildInputs` 后 patchelf 会写进 ELF 的 RPATH，运行时才解析得到；否则加载阶段就 `error while loading shared libraries: libssl.so.3`，进程秒退、窗口都不出。
- **`makeWrapper` 的自举坑**：deb 里唯一的可执行文件就叫 `sqlkit`，若 `makeWrapper $out/bin/sqlkit $out/bin/sqlkit`（源=目标同一），wrapper 会覆盖掉那个 ELF，而 wrapper 最后一行又是 `exec ".../bin/sqlkit"`——于是它 exec 自己，无限自举、CPU 打满、永远不出窗口。标准做法（与 nixpkgs 里所有 Tauri 包一致）：真身改名收进 `.sqlkit-wrapped`，wrapper 留在 `$out/bin/sqlkit`。

运行时还设了 `WEBKIT_DISABLE_DMABUF_RENDERER=1` 与 `GDK_BACKEND=wayland,x11`：WebKitGTK 在 niri 这类 wlroots 合成器上走 DMA-BUF 渲染容易白屏。

## 案例三：billion-context（`modules/home/ai/billion-context.nix` + 同目录锁文件）

上游**只发 npm 包**（预编译的 `dist/`，没有构建步骤），所以用 `buildNpmPackage` 把 `billion-context` 和依赖（zod、mysql2、可选 jimp）一起钉进 store。锁文件 `package.json`/`package-lock.json` 就放在模块目录里，是**入库**的。

- `dontNpmBuild = true` + `npmRebuild = false`：`dist/` 随包发布，跑上游 build 需要它的 `kernel/` 子模块和 tsup。
- wrapper 做了两件必要的事：
  1. `--set ACP_AUTO_UPDATE 0`：代理会自更新（每 3 分钟检查 npm 然后 `npm install -g` 到自己目录），而 store 只读，这一步只会报错。升级必须走这里的 `version`。
  2. `--prefix PATH : ${nodejs}`：`bili plugin install claude/codex/...` 会往客户端配置里写 `node <root>/dist/...` 形式的 hook/MCP 命令，node 必须在 PATH 上。另外 `better-sqlite3` 引擎是运行时自己下到 `~/.cache/billion-context` 的，用 Node ≥ 22 的内置 `node:sqlite` 也行。

**升级三步**（写在文件注释里，因为漏一步就 build 失败）：

```bash
cd modules/home/ai/billion-context
npm install --package-lock-only --ignore-scripts
nix run nixpkgs#prefetch-npm-deps -- package-lock.json
# 再把新的 npmDepsHash 填回 billion-context.nix
```

### claude lane：`bili plugin install claude` 改的全是仓库外文件

`bili` 本体是压缩代理（`bili` / `bili-proxy` 两个命令），另外提供一层「接入某个客户端」的胶水。`bili plugin install claude` 写三处，**都在仓库外**：

| 写入位置 | 写什么 |
| --- | --- |
| `~/.claude/settings.json` 的托管块 | `env.ANTHROPIC_BASE_URL=http://127.0.0.1:18787/bili/https://api.anthropic.com`；`env.DISABLE_AUTO_COMPACT=1`（关掉客户端自己的压缩，否则和代理的压缩叠两层）；`hooks.SessionStart` / `hooks.SubagentStart` |
| `~/.claude.json` 的 `mcpServers.bili` | stdio 形式的 MCP 入口 `claude-mcp-entry.js` + `env.BILI_MCP_PROXY=http://127.0.0.1:18787`——`acp_status` / `acp_cache` 这两个工具来自这里 |
| `~/.claude/commands/acp-cache.md` | `/acp-cache` 斜杠命令（报告的是代理侧的缓存账，不是 claude 自己的用量面板） |

**hook 里嵌的是本包的 nix store 路径**（`…-billion-context-0.1.213/lib/node_modules/billion-context-env/node_modules/billion-context/dist/claude-native-bootstrap.js`）。所以升级上面那个 `version` 之后必须**重跑一次** `bili plugin install claude`：否则 settings.json 还指着旧 store 路径，nix GC 一跑客户端 hook 就整个失效——表现是压缩/计数全没了，而 claude 本体照常能用，很容易当成「插件没生效」。

两条附带边界：

- `claude plugin marketplace add ranxianglei/billion-context` + `claude plugin install billion-context`（0.1.215）是**另一条路**，它从 GitHub 克隆：本机 GitHub 直连不通，命令要带 `https_proxy=http://127.0.0.1:10800`，超时给足（300s 起，短了会静默 abort）。
- Desktop 的 Code tab 不经过这个代理（上游 #2290），那边既没压缩也没计数；只有 CLI 会话走 `18787`。
- 端口 `18787` 在**下一次 claude 会话**由 SessionStart hook 拉起，装完立刻去看 `ss -ltnp` 看不到它是正常的。

## 案例四：dsh（`modules/home/ai/deepseek-harness.nix`）

`writeShellApplication` 里套 `fnm exec`，再套 `npx --package=@deepseek-ai/dsh@0.3.0-rc.4`，真正的入口由一个独立的 `writeShellScript` runner 用 `node --expose-internals` 启动。

### 为什么 node 必须来自 fnm

dsh 0.2.x 的宿主层（`dsh-app-boot` 的 `installRuntimeInterception`）用原生 addon `node-addon-require-builtin` **反汇编运行中 node 的机器码**来定位 V8 getter 偏移，所以只认官方发布的 node 二进制。nixpkgs 自编的 node 会在宿主准备阶段硬失败：

```
node-addon-require-builtin unsupported: Unsupported/no-getter
(x64 sysv getter is not a recognized this->field accessor)
```

（`nodejs-slim-24.19.0` 与 `nodejs-26.8.2` 实测都一样。）所以 `runtimeInputs` 里**刻意不放任何 node**；`dsh_node="${DSH_NODE_VERSION:-26}"`，取不到时在进 dsh 之前就报错并提示 `fnm install 26`，而不是让人去看那段看不懂的 addon 报错。

### `pnpmOnly` 为什么存在

`dsh plugin` 把参数转发给 profile 目录里的 pnpm，所以 pnpm 必须在 dsh 进程的 PATH 上；但 `pkgs.pnpm` 自己带 `node`/`npx`/`corepack`，直接加进 `runtimeInputs` 会按 PATH 顺序**遮蔽 fnm 给出的官方 node**。于是 `symlinkJoin` + `rm -f $out/bin/{node,npx,corepack}` 只留 `bin/pnpm`、`bin/pnpx`。

`gcc`/`python3`/`gnumake` 只为 node-gyp：像 `dsh-better-sidebar` 依赖的 `node-pty` 这类包要在安装时现场编译原生模块。它们只在 wrapper 的 PATH 上，不进全局环境（`devtools.nix` 里那个 nodejs 24 与 dsh 无关）。

### 用户指令：共享规则和 DSH 补充

跨客户端的个人工作流在 `~/.agents/AGENTS.md` 维护。DSH 专用的委派和 `.docs/` 本地记录规则在 `dotfiles/dsh/agent-rules.md`。`deepseek-harness.nix` 把 `$DSH_HOME/AGENTS.md` 链到它，`~/.dsh/AGENTS.md` 也指向同一份补充。链接就位后，两份规则的正文都可直接修改，新会话读取时无需 rebuild。

### 仓库外状态：插件

`dsh plugin --profile web add …` 装出来的插件落在 `$DSH_HOME/profiles/<profile>/`（`DSH_HOME = ${xdg.dataHome}/deepseek-harness`）：

- `package.json` 的 `dsh.profile.bundles` + `node_modules` —— **不在版本库内**，`git status` 看不到；
- `compatibility.json` 的逐版本豁免 `{"<包>@<版本>": ["<runtime 版本>"]}`——会让不兼容被静默放过，升级到真正兼容的版本后应删掉条目；
- `pnpm-workspace.yaml` 的 `allowBuilds`（pnpm 11 要求逐个表决安装期脚本，占位文字会让 pnpm exit 1 → dsh 判定插件操作失败，**哪怕包其实已经装好**）与 `minimumReleaseAgeExclude`。

**升 runtime 必须跟着升插件**：dsh 启动时按 `peerDependencies` 逐个检查 bundle，不匹配就整包 skip。判断依据是插件自己的 peer 范围，不是版本号或发布时间：

```bash
curl -s https://registry.npmjs.org/dsh-better-sidebar \
  | jq -r '.versions | to_entries[] | "\(.key)\t\(.value.peerDependencies["@deepseek-ai/dsh-agent"] // "-")"'
```

改 bundles 后必须**重启**该 profile 的 dsh 进程才生效（`patchReload: live` 只管 patch 文件）。

## 案例五：pi（`modules/home/ai/pi.nix`）

最简单的那个：`pkgsUnstable.pi-coding-agent`。26.05 的 nixpkgs 里还停在 0.75.4，unstable 已 1.5.2；MIT、不涉及 unfree；`mainProgram = pi`，不像 dsh 要走 npx；只要求 Node ≥ 20.6，没有原生 addon 那套坑。`flake.lock` 的 `nixpkgs-unstable` 曾临时钉在某个提交（分支还没带上升级），分支前进后 `nu nixpkgs-unstable` 即可回到分支头。

## 案例六：Antigravity CLI（`modules/home/ai/antigravity-cli.nix`）

Google 的 Antigravity 有两条独立产品线：**IDE**（2.x，闭源 VS Code 定制，`antigravity-ide`）和 **CLI**（1.x，命令名 `agy`，agent-first 的终端 agent）。本仓库只装后者，而且是纯 flat 二进制 pin。

### 为什么自己打包

nixpkgs 里没有 `agy`：26.05 只有旧的 `pkgs.antigravity` 1.23.2（已废弃的产品名，构建产物可执行叫 `antigravity`），unstable 里是 `antigravity-ide` 2.7.0 —— 都是 IDE 那条线，跟 CLI 不是一个东西（版本号也不同步）。上游 CLI 只发预编译二进制：`install.sh` 从 GCS 拉一个 tar，tar 里**只有一个文件**。

### pin 什么：manifest 里的三个字面量

```nix
version = "1.5.22";
build = "5241614164164608";   # url 里的 <version>-<build> 段
# https://storage.googleapis.com/antigravity-public/antigravity-cli/1.5.22-5241614164164608/linux-x64/cli_linux_x64.tar.gz
# 104,935,968 B ≈ 105 MB，sha512 见 manifest
```

manifest 在 `https://antigravity-cli-auto-updater-974169037036.us-central1.run.app/manifests/linux_amd64.json`，按平台分文件（`linux_amd64` / `linux_amd64_musl` / `linux_arm64` …），本机要的是 `linux_amd64`。它给的 hash 是 **hex 的 sha512**，写进模块要转 SRI（`nix hash convert --hash-algo sha512 --to sri <hex>`），用 `sha512sum` 对下载物核一遍最省事。

### 安装：`dontUnpack` + 改名

tar 内文件名是 `antigravity` 而不是 `agy`，所以不走 `unpackPhase`：

```nix
dontUnpack = true;
installPhase = ''
  tar -xzf $src antigravity
  install -Dm755 antigravity $out/bin/agy
'';
```

二进制是 Go + cgo 的动态 ELF，`NEEDED` 只有 glibc 那一组（`libresolv`/`libpthread`/`libm`/`libdl`/`librt`/`libc`），所以 `autoPatchelfHook` 补一次 interpreter 就够，**不需要** `buildFHSEnv`（对比 [ToDesk](../apps/desktop-applications.md) 那种要 FHS 的）。`dontStrip = true`：Go 的 pclntab 就是它的符号表，strip 掉之后崩溃栈和 `--version` 的 build info 会失真。

### 不要跑 `agy install`

官方 `install.sh` 干两件事：把二进制放进 `~/.local/bin/agy`，然后跑 `agy install` 写 PATH/alias 到 `~/.zshrc` / `~/.profile` / `~/.bashrc` / `~/.zprofile`。本仓库里这几个文件都是 home-manager 生成的 store 软链，写入必然报错；而 PATH 已经由 `home.packages` 提供，那一步本来也不需要。

### 自更新：wrapper 关掉

上游在普通运行时会起后台更新进程去替换自身，在只读 store 里必然失败。`strings` 里能查到 `AGY_CLI_DISABLE_AUTO_UPDATE`，所以外面套一层 `symlinkJoin` + `wrapProgram $out/bin/agy --set AGY_CLI_DISABLE_AUTO_UPDATE 1`。**升级因此不能靠程序自己**：改 `version` / `build` / `hash` 再 `nr`。

### 白名单：pname 要与白名单一致

CLI 是闭源产物，`meta.license = unfree`，放行写在 `modules/nixos/base.nix` 的 `allowUnfreePredicate` 里，值必须是内层 derivation 的名字（`antigravity-cli`）——外层 `symlinkJoin` 起的 name（`antigravity-cli-1.5.22`）不参与判定。

## 共性：仓库里 pin 什么，仓库外留什么

| 案例 | 仓库里 pin 的 | 仓库外的真实状态 |
| --- | --- | --- |
| DBeaver EE | version / url / hash / agentJar 路径（jar 本身入库） | license key（`~/.local/share/DBeaverData/...`） |
| SqlKit | version / url / sha256 | 无 |
| billion-context | version / 锁文件（入库）/ npmDepsHash | `~/.cache/billion-context` 里运行时下下来的引擎；claude lane 写进 `~/.claude/settings.json`、`~/.claude.json` 的托管块（**hook 钉死 store 路径，升 version 后要重跑 `bili plugin install claude`**） |
| dsh | runtime 版本、wrapper、DSH 专用用户指令 | 共享用户规则、整套插件目录、`compatibility.json`、`pnpm-workspace.yaml` |
| Antigravity CLI | version / build / sha512 | 无（`AGY_CLI_DISABLE_AUTO_UPDATE=1` 关掉自更新，凭证由 `agy` 自己管） |
| pi | unstable 输入 | 无 |

**共同模式**：仓库只 pin"能复现同一份产物"的最小字面量；凡是运行时会写、会下载、会自更新的东西（自更新、插件、license、缓存）一律退出仓库，并用 wrapper 把这些行为关掉或改写（`ACP_AUTO_UPDATE=0`、删 `jre/`、`pnpmOnly`）。这样 `nix flake check` 与 rebuild 才是幂等的。

## 相关内容

- [包源与二进制缓存](../mechanisms/package-sources-and-caches.md) —— unfree/insecure 放行与 unstable 单包覆盖的完整规则
- [陷阱索引](../operations/known-pitfalls.md) —— dsh 插件对齐、GitHub Releases 不可达等按症状查
- [命令行工具分组](cli-tool-groups.md) —— 同一层里不需要自打包的那些包
