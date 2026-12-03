---
type: mechanism
title: 包源与二进制缓存：stable、unstable、上游 flake 与四方 cache
description: "「这个包从哪来」的全部规则：默认 26.05、pkgsUnstable 单包覆盖与「直接取上游 flake 的包」三档的标准姿势、unfree 与 insecure 的收窄放行、overlays.pinned 为什么只增不替换，以及 substituter 四源选型——nix-daemon 不继承 shell 代理这件事如何决定了为什么挂直连可达的镜像、nixConfig 为什么不生效、上游 cachix 没命中时为什么只能本地编译、首次激活为什么要手工预取一次。"
tags: [packages, unstable, unfree, insecure, substituters, overlays, cache]
verified:
  - by: openwiki/0.9.0
    at: 2026-12-03T06:36:15.278Z
sources:
  - id: openwiki-source-3eda5d2b85501c78fc0ba02d
    resource: repo://flake.nix
  - id: openwiki-source-7915fc380c7e748aa0826274
    resource: repo://modules/home/ai/antigravity-cli.nix
  - id: openwiki-source-7db1d4e1216a609f0fc45933
    resource: repo://modules/home/ai/codex.nix
  - id: openwiki-source-359972deb8d5a800b58ab1b6
    resource: repo://modules/home/ai/pi.nix
  - id: openwiki-source-9a566fdf05a77e44bcb80840
    resource: repo://modules/home/apps.nix
  - id: openwiki-source-225883766e192aae0df53e77
    resource: repo://modules/home/shell.nix
  - id: openwiki-source-cb4f6da9ff8e972d0bcfbcb0
    resource: repo://modules/home/wechat.nix
  - id: openwiki-source-5aa0bdb44bb756ae47154906
    resource: repo://modules/nixos/base.nix
  - id: openwiki-source-4b04f21450d5d6a346b6324d
    resource: repo://modules/nixos/kernel.nix
generated: { by: "pi", at: "2026-12-03T06:36:15.278Z" }
---

# 包源与二进制缓存

## 四档来源，按顺序判断

| 档 | 写法 | 什么时候用 |
| --- | --- | --- |
| 默认 | `pkgs.foo` | 一切正常情况。26.05 里有、版本够用 |
| 单包吃 unstable | `pkgsUnstable.foo` | 26.05 缺这个包、版本落后到不可用、或上游 tag 已删导致 stable 那份永久构建失败 |
| 上游 flake 的包 | `inputs.foo.packages.${system}.default` | 上游自己维护 flake 且它的包按自带的 nixpkgs pin 构建，跟随本仓库会版本错配 |
| 自己打包 | `writeShellApplication` / `appimageTools` / `buildNpmPackage` / `overrideAttrs` / `fetchurl` + `dontUnpack` | 三个 nixpkgs 都没有，或官方发行物必须整形 |

**注意第三、第四档的区别**：上游 flake 那档是"复用上游的构建脚本"，自己打包这档连构建都不用——像 `antigravity-cli` 只是把上游发的 flat 二进制 tar 解出来、改个名、`autoPatchelfHook` 补一次 interpreter，pin 的字面量就是 `version` / `build` / `sha512` 三个（详见 [自打包软件](../apps/custom-packaged-software.md)）。

**目前 `pkgsUnstable` 的五个使用者**（不多不少，加第六个之前先看下面的代价）：`wechat`、`gui-for-singbox`、`emacs-pgtk`、`pi-coding-agent`、`codex`。前三项是"26.05 里太旧/不存在"（`gui-for-singbox` 更是上游 tag 已删），后两项是版本差距太大；共同特征是**只取包、不接模块**。

### 第三档：直接取上游 flake 的包（ghostty）

```nix
package = inputs.ghostty.packages.${pkgs.stdenv.hostPlatform.system}.default;
```

这条路的取舍和 `pkgsUnstable` 不同，判断依据也不同：

- **为什么不走 unstable**：nixpkgs 26.05 钉在 1.3.1、`nixos-unstable` 也落后于上游，而上游 flake 自带 Zig 工具链与 GTK 依赖，能拿到当前发布版（`1.4.1-dev`）。
- **为什么不能加 `nixpkgs.follows`**：它的 `nix/package.nix` 是按自带 pin 的 nixpkgs 构建的（Zig 0.17 / GTK 4.22 / fontconfig 2.18），跟随本仓库 26.05 会版本错配；缓存产物也是照它那份构建的。
- **缓存现实**：产物只在 `ghostty.cachix.org` 上（上游 `.github/workflows/nix.yml` 只有 check-zig-cache 作业，不构建发布产物）。实测 store 路径 `9bgz53c6fgnqv9zy4hcl7klacmx20y5k-ghostty-1.4.1-dev+19da8d4-nix` 的 narinfo 是 **404**，连 tag `v1.4.0` 那条也 404 —— 所以别把 cachix 当成"一定命中"，首次 `nr` 要预期本地 zig build。
- **它的 nixConfig 不会自动生效**：和 CachyOS 内核同理，必须在本仓库 `base.nix` 里再抄一份 substituter + key。

### 单包吃 unstable 的代价

- store 里多一份 GTK/WebKit/Node 闭包（挂 GC root，**不会自动清**）。
- 不在 cache.nixos.org 上的包（`gui-for-singbox` 的 `meta.hydraPlatforms = [ ]`）首次 switch 会本地编译——是编译，不是下载，换镜像没用。
- 版本节奏交给 `nixos-unstable`，`nu` 不带参数时会一起动；想控节奏就用 `nix flake update nixpkgs-unstable` 单独走。

## unfree 与 insecure：两种放行，两种写法

**unfree 白名单**（系统层 `base.nix` 的 `allowUnfreePredicate`，L89-L117）放的是"闭源但我要用"的包，收窄到包名：`google-chrome`、`obsidian`、`feishu`、`claude-code`、`opencode`、`vscode`（1.146.0，自己顶的版本，见 [桌面应用](../apps/desktop-applications.md)）、`antigravity-cli`（命令 `agy`，自己 pin 的闭源 flat 二进制，见 [自打包软件](../apps/custom-packaged-software.md)）、`vmware-workstation`、`dbeaver-ee`、`todesk`。

两条容易踩的规则：

- **unstable 实例有自己的一份白名单**（`flake.nix` 里 `pkgsUnstable.config.allowUnfreePredicate`，只放行 `"wechat"`）。所以 `wechat` **不在**系统层那份表里——它挪到 unstable 之后，放行也跟着挪了。加新的 unfree 包时先想清楚它走哪个实例，然后只改那一边。
- 注释里"加包时别忘了同步这个白名单"是给未来的自己看的：unfree 包漏放行的报错发生在**求值期**，整个 `nix eval` 都跑不动，不是只影响那一个包。

**insecure 放行**只有一行：`permittedInsecurePackages = [ "pnpm-10.34.0" ]`（`base.nix` L133）。

- 不放行会让**整个 flake 求值失败**（`error: Package ‘pnpm-10.34.0’ is marked as insecure`），连带 `nr`/`nb`/`nc` 全跑不动——这是"局部问题变成全局阻塞"的典型。
- 为什么不直接升 pnpm 11：`iot-edge-ui` 的锁文件是 `lockfileVersion 9.0`，11 会把它重写成 10.0，在共享仓库里多一条无关 diff。
- **别用 `NIXPKGS_ALLOW_INSECURE=1` 糊过去**：只对单次调用生效，换个 shell 又炸，而且 nix-daemon 根本不继承 shell 变量（同下面那条）。
- 放行就等于自担 CVE 风险，所以写法上要**收窄到具体版本**（`pnpm-10.34.0` 而不是 `pnpm`），并在升级后主动删掉这一行。

## overlays：`pinned` 与 `default` 的差别是"全系统重编"与"多一个属性"

```nix
nixpkgs.overlays = [ inputs.nix-cachyos-kernel.overlays.pinned ];
```

- **`pinned`**：只往 `pkgs` 里多塞一个属性 `cachyosKernels`（内核本身来自上游 pin 的那份 nixpkgs），**不替换本仓库的 nixpkgs**。所以 home-manager 26.05、noctalia 的 pin 一个都不动，也不会触发全系统重编。
- **`default`**：会拿**我们的** nixpkgs 去编内核，而缓存里的产物是按上游那份 nixpkgs 构建的——hash 对不上就得在笔记本上跑几小时 Clang+ThinLTO。

所以判据不是"哪个 API 更正规"，而是**缓存里的产物是用哪份 nixpkgs 构建的**。同理 `inputs.nixpkgs.follows` 在这类 input 上一律不能加。

## substituter：四源与选型理由

```nix
extra-substituters = [
  "https://noctalia.cachix.org"
  "https://cache.xinux.uz"
  "https://ghostty.cachix.org"
];
```

加上 `cache.nixos.org`（默认）一共四个源。加 substituter 有两个前提，缺一不可：**源可达** + **key 可信**（一旦给某个源签了名，nix 就会接受它下的包，所以 key 必须照官方文档抄）。三个非默认源各自对应一个 input：

| 源 | 为哪个 input | 命中情况 |
| --- | --- | --- |
| `noctalia.cachix.org` | `inputs.noctalia` | 命中（官方 CI 按自己 nixpkgs 构建，`cachix` 分支永远指向已缓存提交） |
| `cache.xinux.uz` | `inputs.nix-cachyos-kernel` | 命中（见下文的镜像取舍） |
| `ghostty.cachix.org` | `inputs.ghostty` | **未命中**：本仓库当前 drv 的 narinfo 是 404，首次 switch 会本地 zig build |

### 决定性的那条：谁在下载？

这是本仓库最容易估错的一处：

- `modules/home/shell.nix` 里 `nr`/`nb`/`nu`/`nup` 前缀的代理环境变量**只作用于客户端进程**，受益人只有 flake 输入抓取（github / api.github.com）这类请求。
- **下载 store 路径的是 `nix-daemon`**，它由 systemd 拉起，`DefaultEnvironment` 为空、单元里没有 `Environment=` 代理、机器上没有 TUN——**它不继承任何 shell 变量**。

由此得出的结论：**substituter 必须选 daemon 能直连的那个**。

- 上游 CachyOS 内核作者自己的 `attic.xuyh0120.win` 在本机**只有走 10800 代理才连得上、直连不通**。挂它就等于每次内核升级都要 root + 代理手工 `nix copy` 预取，漏一次就退化成几小时本地编译（踩过）。
- 上游 README 列的备用镜像 `cache.xinux.uz` **直连可达**，daemon 自己就能下，零手工步骤。
- 代价是信任方多一个：镜像的 narinfo 是**重新签名**的（整个文件只有 `cache.xinux.uz` 一条 `Sig`），信的是镜像维护者而不是上游 CI 作者，上游也声明不保证它的安全与可用性。
- 想换回 attic（只信一把 key）的**前置条件**是先让 daemon 够得到它：开 TUN，或给 daemon 配代理（并把 `cache.nixos.org` / cachix 放进 `no_proxy`，否则代理没起时连它们一起断）。

### 为什么 `nixConfig` 帮不上忙

上游 flake 的 `nixConfig` 里自带它自己的 cache（CachyOS 的内核、ghostty 的 zig 产物都是），但 `nixConfig` **只在直接操作那个 flake 时生效**；作为本仓库的 `input` 时不会自动带上。所以这些行必须在本仓库显式写——两条 input 各一份，key 从各自上游的 `nixConfig` 抄。

### 首次激活要手工预取一次（唯一的例外）

`nixos-rebuild` 构建新系统用的是**当前**的 `/etc/nix/nix.conf`——里面还没有新加的 substituter，key 也还没被 daemon 信任。所以**加入 substituter 的那一次激活**，内核得在客户端侧先灌进 store（`nix copy` 的下载在客户端做，`sudo` 才受信那把 key）：

```bash
K=$(nix eval --raw --impure ~/nix-config#nixosConfigurations.nixos-adol.config.boot.kernelPackages.kernel.drvPath)
sudo nix copy --from https://cache.xinux.uz \
  --extra-trusted-public-keys "cache.xinux.uz:BXCrtqejFjWzWEB9YuGB7X2MV4ttBur1N8BkwQRdH+0=" \
  "$K^out,modules"
```

**边界很清楚**：只有"daemon 还不认识这个 substituter"的那一次需要手工预取；激活之后 daemon 就认识它了，**以后升级内核不再需要任何手工步骤**。

只取 `^out,modules` 而不是 `^*`：`dev` 那个 output 有约 **609 MiB**（out 25 + modules 156 MiB），而系统运行闭包里并不含它。

### 两个"看起来坏了"其实正常

- **`modules-shrunk` 任何公共缓存里都不会有**：它依赖本机 `rootModules`，逐机不同。但它只是纯 shell 后处理（按 rootModules 挑模块 + 拷固件 + `depmod -a`），几分钟的活，**不是编译**。
- **`nix path-info --store <cache> <path>` 会误报没缓存**（这里被骗过一次）。判断缓存命中**以 curl 的 HTTP 码为准**：取 drvPath 的 hash，分别直连与走代理测 `<substituter>/<hash>.narinfo`。

## 判断清单：加一个包时该问的四句

1. **26.05 里有吗？版本够用吗？** 够用就 `pkgs.foo`，别为了新版本引入第二份闭包。
2. **要 unstable 的话，是缺包还是缺版本？** 缺包 → 先确认是不是该走自己打包；缺版本 → 再问一句「上游有 flake 且版本跟它自己的 nixpkgs 强绑定吗」：是（如 ghostty）就取 `inputs.foo.packages`，否则 `pkgsUnstable.foo`。
3. **它 unfree / insecure 吗？** unfree → 改对应实例的白名单（注意系统实例与 unstable 实例是两份）；insecure → `permittedInsecurePackages` 收窄到版本，并写下撤销条件。
4. **它的产物在缓存里吗？** 不在（`hydraPlatforms = [ ]`、自己打的包、上游 cachix 没命中）就预期首次 switch 会本地编译；在的话确认 daemon 能直连那个源。

## 相关内容

- [flake 装配](../architecture/flake-composition.md) —— `pkgsUnstable` 实例与 follows 决策的全貌
- [自己打包的软件](../apps/custom-packaged-software.md) —— 第三档的四个实例
- [系统基础层](../systems/system-foundation.md) —— `base.nix` 里 zram / 防火墙 / substituter 的整体位置
- [缺陷与陷阱索引](../operations/known-pitfalls.md) —— pnpm insecure、attic 只能走代理、path-info 误报
