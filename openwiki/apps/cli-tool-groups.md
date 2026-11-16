---
type: module-group
title: 命令行工具分组：开发、容器、物联网与网络排查
description: modules/home 里按主题打包的四个工具文件与两个基础层文件各自装什么、为什么这样分组，以及"需要特权的东西不进这里"这条分界线。
tags: [packages, cli, devtools, containers, iot, networking, home-manager]
verified:
  - by: openwiki/0.9.0
    at: 2026-11-12T06:28:46.688Z
sources:
  - id: openwiki-source-a30092c6c72ad00e892eed2c
    resource: repo://modules/home/cli.nix
  - id: openwiki-source-e0678fb4ef3672091781cd29
    resource: repo://modules/home/devtools.nix
  - id: openwiki-source-272d84c78dbe7f37a9216279
    resource: repo://modules/home/edge.nix
  - id: openwiki-source-bec8ee7d6a097df58f65f43a
    resource: repo://modules/home/git.nix
  - id: openwiki-source-ec3e38afd612080de73439bf
    resource: repo://modules/home/iot.nix
  - id: openwiki-source-7d247dcb04c3dd67a008e304
    resource: repo://modules/home/network.nix
  - id: openwiki-source-173c9b81bdfb9ab0e8cadcda
    resource: repo://modules/nixos/packet-capture.nix
generated: { by: "pi", at: "2026-11-12T06:28:46.688Z" }
---

# 命令行工具分组

`modules/home/` 里除了给单个程序写模块的那些文件（ghostty、foot、nvim…），还有一组"一个文件一个主题、里面若干包"的模块。它们本身几乎没有逻辑，价值全在**分组规则**和**注释里记的取舍**——这里记的是那些规则。

## 分组的分界线：特权

一条贯穿整层的规则：**任何需要 setcap wrapper、systemd unit、用户组或系统级配置的东西都不在这一层**。

| 想装的东西 | 落点 | 原因 |
| --- | --- | --- |
| tcpdump / wireshark | `modules/nixos/packet-capture.nix` | 要给二进制挂 `cap_net_raw` 并配 `pcap` / `wireshark` 组 |
| localsend 的 53317 端口 | `modules/nixos/base.nix` | 防火墙规则在系统层 |
| ollama（本地推理服务） | `modules/nixos/ollama.nix` | 需要 `/dev/kfd`、`/dev/dri` 设备权限与 systemd 沙箱 |
| mqtt / redis / mysql **server** | `deploy/` 的 docker compose | 常驻服务的运行状态不进 Nix 声明（见 [本地服务](../integrations/local-services-and-llm.md)） |
| 对应的 **client** | 这一层（`iot.nix`） | 没有配置、参数全在命令行 |

所以看到一个工具"没出现在模块表里"，先判断它是不是被这条线推到了系统层或 docker 层。

## 两个基础层文件

### `cli.nix` —— 先找 `programs.*`，没有再散装

```nix
programs.fzf = { enable = true; enableZshIntegration = true; };
programs.zoxide = { enable = true; enableZshIntegration = true; };
programs.eza = { enable = true; enableZshIntegration = true; };
programs.bat.enable = true;
programs.direnv = { enable = true; nix-direnv.enable = true; };
```

取 `programs.*` 而不是 `home.packages` 的唯一理由是**集成脚本**：`enableZshIntegration` 会生成 zsh 侧的初始化 hook（`zoxide init zsh`、`fzf --zsh`、eza 的别名），散装装包只给你二进制。没有集成需求的（`ripgrep`、`jq`、`btop`、`gdu`…）一律走 `home.packages`。

注意 `cli.nix` 里同时装了 `icu`：那是给**编译期**的 `pkg-config` 用（有些项目的构建脚本按 `ICU_*` 找库），和 `modules/nixos/compat.nix` 给 nix-ld 补的那个 `icu` 是两回事，一个在用户 PATH、一个在 `LD_LIBRARY_PATH`。

### `git.nix` —— 身份信息不进仓库

`programs.git` 只写与机器无关的部分（`init.defaultBranch = "main"`、`fetch.prune`、`core.editor = nvim`、忽略 `*.swp`），姓名与邮箱通过 `includes` 指向 `~/.config/git/local.conf`——**仓库外的手工文件**，`git status` 里看不到。新机器上不建这个文件，`git commit` 会因为没有 identity 报错，这是预期行为而不是配置漏了。

`core.editor = "nvim"` 与 `modules/home/nvim.nix` 的 `EDITOR`/`VISUAL` 重复但都保留：前者给 git 内部调用（`git commit` 的编辑器、rebase todo），后者给所有认 `$EDITOR` 的程序，两条链没有共同的单一来源。

## `devtools.nix` —— 三套运行时，每套都有自己的"不能并存"约束

这个文件是全仓库坑最密的一个，因为**三套语言运行时各自解决的是不同层面的冲突**。

### Java：只能有一个 JDK

```nix
javaJdk = pkgs.jdk21;
```

- `home.path` 是 `buildEnv { paths = cfg.packages; }`，**没传 `ignoreCollisions`**（默认 `false`）。同时装 jdk17 + jdk21 会在 `bin/java` 上撞车、构建直接失败。多版本需求一律推给工程内的 `direnv` + devShell。
- 变量名刻意不叫 `jdk`：下面的 `home.packages` 是 `with pkgs; [ ... ]`，而 `pkgs` 里正好有 `jdk` 属性，`with` 会遮蔽外层 `let` 绑定——改名成 `jdk17` 时列表里仍会静默装回 jdk21。
- `JAVA_HOME` 必须写 `${javaJdk.home}`（`$out/lib/openjdk`），不能写包路径：`$out` 顶层只有 `bin/`、`include/` 的软链，`release` 文件在 `$out/lib/openjdk/release`，jdtls 与 gradle 都要读它。
- `JDTLS_JAVA_HOME` 与 `JAVA_HOME` **故意分开**：工程 devShell 会把 `JAVA_HOME` 换成 jdk8，但 jdtls 1.58 自己只能跑在 17/21 上，用 jdk8 启动会报 `Unrecognized option: --add-modules=ALL-SYSTEM` 直接退出。所以前者钉死全局 JDK，项目编译目标仍跟 `JAVA_HOME` 走。
- 三个变量都走 `home.sessionVariables` 而不是 NixOS 的 `programs.java`：后者是 `environment.shellInit`，只对登录 shell 生效，而 nvim 是从 niri / foot 起的进程，拿不到。

### jdtls：不是"哪个快"，是"哪个下得完"

`jdtls = pkgs.jdt-language-server`（包名不是 `jdtls`，`nix eval nixpkgs#jdtls` 会报 `Did you mean one of gitls or natls?`）。

决定性的理由不是速度——两边实测都慢——而是**下载能不能活下来**：mason 的安装跑在 nvim 进程里，nvim 退出就 abort，51MB 基本不可能在一次会话里下完；nix 的下载归 `nix-daemon`，可以跨多次 `nr` 续传。`JDTLS_HOME` 指向 `${jdtls}/share/java/jdtls`（nixpkgs 的 `installPhase` 把上游 tarball 重排过，`plugins/`、`features/`、`config_linux/` 都在这里，`bin/jdtls` 才在 `$out/bin`），该目录下**没有** `lombok.jar`——上游 tarball 就不带，nvim 侧有 `fs_stat` 守卫。

编辑器侧的完整故事在 [编辑器环境](../editors/neovim-and-emacs.md)。

### Rust：rustup 是唯一来源，且必须前插 PATH

```nix
rustup                          # home.packages 里只有这个
home.sessionPath = [ "${config.home.homeDirectory}/.cargo/bin" ];
```

- **不能与 `pkgs.rustc` / `pkgs.cargo` 并存**：同一个 `buildEnv` 不忽略冲突，`/etc/profiles/per-user/keith/bin` 里的 rustc 会永远排在 `~/.cargo/bin` 前面，rustup 的 shim 等于没装。
- `rust-analyzer` / `rustfmt` / `clippy` 也不从 nixpkgs 或 mason 装，走 `rustup component add`，这样 `rustaceanvim` 与 `conform` 按 PATH 找到的版本与 toolchain 严格对齐。
- 官方 toolchain 是动态链接的预编译 ELF，能跑靠 `modules/nixos/compat.nix` 的 `programs.nix-ld`；链接器由 `modules/home/nvim.nix` 装的 gcc 提供。
- 初始化的那三条命令（`rustup-init -y --no-modify-path && rustup default stable && rustup component add …`）在**仓库外**，属于手工状态，`git status` 看不到；`~/.rustup` 也不受 nix GC 管。

### Node 与 pnpm：钉在不破坏别人锁文件的那一档

- `nodejs`（24.x）不降到 `nodejs_20`：`iot-edge-ui` 的 CI pin 的是 20.9，但工程是 vite4 + vue3，24 上跑得动；降全局 node 会牵连其它项目，而 20 已在 EOL 边缘。
- `pnpm_10` 而不是 nixpkgs 默认的 `pnpm`（11）：那类工程的锁文件是 `lockfileVersion 9.0`，11 会重写成 `10.0`，在共享仓库里就是一条无关 diff；8 又读不了 9.0。10 是"能读现有锁文件"里最保守的一档。
- 代价：`pnpm_10` 被 nixpkgs 标成 insecure，放行写在 `modules/nixos/base.nix` 的 `permittedInsecurePackages`——**不放行整个 flake 求值就失败**，而且 `NIXPKGS_ALLOW_INSECURE=1` 只在单次调用生效、`nix-daemon` 根本不继承（见 [包源与缓存](../mechanisms/package-sources-and-caches.md)）。

## `edge.nix` —— 容器与 k8s

- **podman 只做 rootless，且刻意不碰 docker socket**：`services.podman.enable` 只写 `~/.config/containers/{policy,registries,storage,containers}.conf` 四份配置；不开 `dockerCompat` / `dockerSocket`，因为那两个在系统层而且会和 `modules/nixos/docker.nix` 抢 `/var/run/docker.sock`。rootless podman 优先读 `~/.config/containers`，所以**不需要**系统层的 `virtualisation.podman`。前提 `/etc/subuid`、`setuid` 的 `newuidmap` 本机已具备。
- **k9s 走 HM 模块**（它生成 `~/.config/k9s/*.yaml`），`refreshRate` 从默认 2 秒放宽到 5 秒：集群在远端、kubectl 还要走代理，每次刷新就是一轮 API 往返。`ui.enableMouse = true` 是因为 niri 直接把滚轮事件给窗口。
- `helm` / `kubectl` / `kubectl-convert` / `kubectx` 只能进 `home.packages`：26.05 的 home-manager 里没有 `programs.helm` / `programs.kubectl`。`helm plugin install` 装的插件落在 `~/.local/share/helm/plugins`，`~/.kube/config` 与各种 token 都不进仓库。

## `iot.nix` —— 客户端都在这里，server 都不在

- `mqttui`（TUI）、`mosquitto`（只要 `mosquitto_pub`/`_sub`）、`redis`（只要 `redis-cli`）、`mysql84.client`（对齐 MySQL 8.x server 的 dump 格式）：全是客户端。broker / Redis / MySQL 本体走 `deploy/` 的 compose（见相关页），**刻意不用** `services.mosquitto` —— 那要端口、认证文件、持久化目录一套系统级配置，而本机本地服务统一在 docker 里。
- `another-redis-desktop-manager` 是仓库里少数就地打包 GUI 的案例：nixpkgs 没有这个包，用 `appimageTools.wrapType2` 包上游 AppImage，`extraPkgs = [ libxshmfence ]` 补齐 AppImage 主程序直接链接、但 `defaultFhsEnvArgs.multiPkgs` 漏掉的库（不补会报 `libxshmfence.so.1` 缺失），`--ozone-platform-hint=auto` 让 Electron 走 Wayland 而不是 XWayland。AppImage 不带 `.desktop`，所以另外用 `xdg.desktopEntries` 写一个：`exec` 用包装脚本的**绝对 store 路径**（启动器不继承 shell PATH），`StartupWMClass` 必须与上游 WM_CLASS 一致（否则启动器认成另一个程序、还会多开一个重复条目）。
- `picocom` 现在要 `sudo`：udev 把 `ttyUSB*`/`ttyACM*` 归到 `dialout` 组，而 `keith` 不在里面；加组是系统层的决定（`hosts/nixos-adol/default.nix` 的 `extraGroups`），这个模块故意不动。
- `mbpoll`（Modbus）、`socat`（管道/端口转发）都属于"没有配置文件、参数全在命令行"，所以只是把包装上。

## `network.nix` —— 扫描与带宽，抓包不在这里

- `nmap`：默认的 TCP connect 扫描（`-sT`）普通用户就能跑，所以装在家目录这层没问题；`-sS` / `-O` / 构造原始包要 root，直接 `sudo`，**不需要** setcap wrapper（这点和 tcpdump/wireshark 不同，那两个的日常用途就是抓包，所以值得给 wrapper + 组）。
- `iperf3`：本机只当客户端。`base.nix` 的防火墙只放行了 localsend 的 53317，**没放 5201**，要当服务端收数据得先改系统层。
- `grpcurl`：服务开了 server reflection 就能 `grpcurl -plaintext host:port list`，没开就自己 `-proto` + `-import-path`。

## 相关内容

- [本地服务：docker compose 后端与 ollama 本地推理](../integrations/local-services-and-llm.md) —— server 侧的对照面
- [编辑器环境：Neovim 与 Emacs](../editors/neovim-and-emacs.md) —— jdtls / rustup / JAVA_HOME 的消费方
- [包源与二进制缓存](../mechanisms/package-sources-and-caches.md) —— `pnpm_10` 的 insecure 放行为什么必须在系统层
