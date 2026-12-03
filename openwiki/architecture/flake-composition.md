---
type: architecture
title: flake 装配：输入、参数注入与两个 nixpkgs
description: 单 host 单用户的装配全貌：九个 input 各自的 follows 决定与可观测后果、specialArgs 与 home-manager.extraSpecialArgs 的双路传递必要性、pkgsUnstable 独立实例的边界，以及 outputs 里 nixosSystem 的接线方式。
tags: [flake, inputs, follows, special-args, home-manager, overlays]
verified:
  - by: openwiki/0.9.0
    at: 2026-12-03T06:36:15.278Z
sources:
  - id: openwiki-source-3eda5d2b85501c78fc0ba02d
    resource: repo://flake.nix
  - id: openwiki-source-4c56e28241352ee8585b7bf2
    resource: repo://home/keith/default.nix
  - id: openwiki-source-89533bc9f8c3a11a60c6d844
    resource: repo://hosts/nixos-adol/default.nix
  - id: openwiki-source-7915fc380c7e748aa0826274
    resource: repo://modules/home/ai/antigravity-cli.nix
generated: { by: "pi", at: "2026-12-03T06:36:15.278Z" }
---

# flake 装配

## 形状

一个 host、一个用户，全部硬编码在 `outputs` 的 `let` 里：`system = "x86_64-linux"`、`username = "keith"`。`nixosConfigurations.nixos-adol` 是唯一的外露产物，没有 `devShells`、没有 `packages`、没有 `checks`。加第二台机器意味着改 `outputs` 的展开方式并把这两个字面量参数化——现在没做，因为做参数化的成本（每个模块多一个参数、`specialArgs` 变复杂）换不来当前收益。

`outputs` 的函数头只解构了 `nixpkgs` 与 `home-manager`，其余输入通过 `inputs@` 转发给 `specialArgs` 让模块自己取（`inputs.noctalia`、`inputs.zen-browser` 都是在模块里现取的，不在 `outputs` 里预先求值）。

## 九个 input 与 follows 决策

follows 的本质是一次取舍：**加 follows** 换来"同一份 nixpkgs、单一闭包、模块语义与库版本一致"；**不加 follows** 换来"保住上游按自己 nixpkgs 构建的缓存与补丁"。判断标准不是习惯，而是**后果会不会显现**。

| input | follows | 决定与可观测后果 |
| --- | --- | --- |
| `nixpkgs` | — | `nixos-26.05` 分支，全仓库的基准 |
| `nixpkgs-unstable` | **不加** | 加了就等于又换回 26.05 的包、等于没换。用 `nixos-unstable` 而不是 `nixpkgs-unstable`：这里只要包，不需要 NixOS 模块的测试集 |
| `home-manager` | `nixpkgs.follows = "nixpkgs"` | 单一 `pkgs` 实例；`release-26.05` 与系统同版本，选项语义不漂移 |
| `noctalia` | **不加** | 官方 Cachix 是按它自己的 nixpkgs 构建的；覆盖 nixpkgs 会改 derivation hash → 全部缓存失效 → 本地编 C++。用 `cachix` 分支而非 `main`：前者永远指向 CI 已缓存的最新增量提交 |
| `zen-browser` | **两个都加** | 见下文，两个 follows 解决的是两个不同的问题 |
| `ghostty` | **不加** | 拿的是上游 flake 的包（`packages.<system>.default`，当前 1.4.1-dev），它的 `nix/package.nix` 按自带 pin 的 nixpkgs-unstable 构建（Zig 0.17 / GTK 4.22）；跟随我们的 26.05 会版本错配，且缓存是照它那份构建的。它的产物只在 `ghostty.cachix.org` 上，substituter / key 必须在本仓库 `base.nix` 再写一遍（上游 `nixConfig` 作为 input 不生效）。接线与回退历史见 [终端栈](../systems/terminal-stack.md) |
| `umbriel` | **不加** | noctalia 官方的 wlroots 合成器，要 wlroots 0.20.1+ / C++23；它没有 cachix，跟不跟都要本地编译，跟着 26.05 反而增加混编风险。用 `git+https` 而不是 `github:` 避开 api.github.com 的 60 次/小时限额 |
| `luciole` | **不加** | 同 umbriel：上游自带 nixos-unstable pin，要较新的 wayland-protocols 与 C++23 编译器；不在 cache.nixos.org 上，首次 switch 本地编译 |
| `nix-cachyos-kernel` | **不加** | 上游 README 明确要求：CachyOS 补丁按特定内核版本准备，跟着本仓库走会版本错配；且缓存产物按它自己那份 nixpkgs 构建。用 `release` 分支 = Hydra CI 已构建完的提交 |

### Zen Browser 为什么两个 follows 都要

```nix
zen-browser = {
  url = "github:0xc000022070/zen-browser-flake";
  inputs = {
    nixpkgs.follows = "nixpkgs";
    home-manager.follows = "home-manager";
  };
};
```

- `nixpkgs follows`：Zen 是**预编译二进制**，靠 `autoPatchelfHook` 链系统库。库版本与系统错配的表现不是构建失败，而是"没有 WebGL / 不认 GPU"这类运行期怪症状（上游 README 的 troubleshooting 也是这么建议的）。
- `home-manager follows`：它的 `homeModules.*` 会 import `${home-manager}/modules/programs/firefox/mkFirefoxModule.nix`。跟着本仓库的 `release-26.05` 走，选项语义（`profiles`/`policies`/`settings`）才和本地 HM 一致；否则会出现"某个选项在我这儿不认"的类型错误。
- **代价**：它的包吃不到上游缓存。可以接受，因为 Zen 只是 repack 上游 tarball，本地构建很便宜——这和 noctalia（C++，构建昂贵）刚好相反，也是两者 follows 决策相反的原因。

### 判断顺序（加新 input 时照这个走）

1. 它是否**产出二进制**且依赖某个 nixpkgs 构建？→ 先假设**不加** follows（保住缓存）。
2. 它是否**提供 NixOS/HM 模块**、且模块内部 import 特定版本的模块文件？→ 必须 `home-manager follows`（以及必要时 `nixpkgs follows`）。
3. 它是否**给系统打补丁**（内核、驱动）？→ 大概率不加，并且要确认上游有没有明确的"别覆盖 nixpkgs"要求。
4. 无论选哪个，把理由写进注释——follows 的方向在 diff 里看不出来，只有注释能阻止下一个人"顺手统一"。

## 参数注入：为什么两边都要传

```nix
specialArgs = { inherit inputs username pkgsUnstable; };
...
home-manager.extraSpecialArgs = { inherit inputs username pkgsUnstable; };
```

NixOS 的模块系统与 home-manager 的模块系统是**两套独立的 `evalModules` 调用**，`specialArgs` 不会穿透。少传一边的表现是：系统模块能拿到 `pkgsUnstable`、home 模块报 `undefined variable`——而报错点往往在很深的 import 里，看起来像"模块写错了"。

`home/keith/default.nix` 的签名是 `{ username, ... }`、`modules/home/ai/pi.nix` 是 `{ pkgsUnstable, ... }`、`modules/home/browsers.nix` 是 `{ inputs, pkgs, ... }`——三种参数分别从这两条路来。

**为什么不用 overlay 注入 `pkgsUnstable`**：overlay 会静默替换全仓库对同名属性的引用（`pkgs.wechat` 变成 unstable 版），没有任何一处 diff 提示"这个包的来源变了"，将来排查"这个包为什么是那个版本"要从 overlay 反推。显式的 `pkgsUnstable.wechat` 让来源写在调用点上。

## `pkgsUnstable`：一个刻意被隔离的 nixpkgs 实例

```nix
pkgsUnstable = import inputs.nixpkgs-unstable {
  inherit system;
  config.allowUnfreePredicate = pkg: builtins.elem (nixpkgs.lib.getName pkg) [ "wechat" ];
};
```

三条边界：

- **只 `import`，不进 `nixpkgs.overlays`，不接系统**。系统 nixpkgs 仍是 26.05；unstable 只以独立实例存在，取到的包自带它那份 GTK/WebKit 闭包，与系统 `pkgs` 并存。
- **`allowUnfreePredicate` 只放行 `"wechat"` 一个名字**。写成 `allowUnfree = true` 会让这个实例失去哨兵作用——将来有新 unfree 包混进来会静默通过，而这个实例正是最容易被误用的地方。
- **`nixpkgs.lib.getName` 而不是解构 `pkg.name`**：前者对 `pkg` 的统一处理正是 `allowUnfreePredicate` 期望的签名。

代价：store 里多一份独立闭包（挂 GC root，不会自动清）；`gui-for-singbox` 不在 cache.nixos.org 上，首次 switch 可能本地编译。这两条都写在 [包源与二进制缓存](../mechanisms/package-sources-and-caches.md) 里，作为"什么时候该走这条路"的反面条件。

## `outputs` 的接线

```nix
nixosConfigurations.nixos-adol = nixpkgs.lib.nixosSystem {
  inherit system;
  specialArgs = { inherit inputs username pkgsUnstable; };
  modules = [
    ./hosts/nixos-adol
    home-manager.nixosModules.home-manager
    {
      home-manager.useGlobalPkgs = true;
      home-manager.useUserPackages = true;
      home-manager.extraSpecialArgs = { inherit inputs username pkgsUnstable; };
      home-manager.users.${username} = import ./home/keith;
    }
  ];
};
```

三个设置各有一个可观测后果：

- **`useGlobalPkgs = true`**：HM 直接用系统那份 `pkgs`（含 `nixpkgs.config`），不自己再 `import nixpkgs` 一次。这保证了 `modules/home/*` 里的 `pkgs` 与 `modules/nixos/*` 里的 `pkgs` 是同一个实例——否则同一个包会出现两份 store 路径。
- **`useUserPackages = true`**：`home.packages` 被装进 `/etc/profiles/per-user/keith`（而不是只进 `~/.nix-profile`）。这条直接决定了 [devtools 里那些"不能并存"的约束](../apps/cli-tool-groups.md)：`home.path` 是一个 `buildEnv`、没传 `ignoreCollisions`，所以 rustc 与 rustup 的 shim 会撞车。
- **`home-manager.users.keith = import ./home/keith`**：`import` 一个目录会取它的 `default.nix`（`home/keith/default.nix`），所以新加 home 模块时要改的是那个 `imports` 列表（现在是 `#L4-L75`，41 条），不是 `flake.nix`。列表按「基础（cli/open/git/shell/starship/nvim）→ 终端与桌面（ghostty/foot/kitty/tmux/media/devtools/python/yazi）→ 桌面会话（niri/umbriel/noctalia/rime）→ AI 工具（dsh/pi/billion-context/codex/antigravity-cli）→ 应用（browsers/apps/clash-party/claude/cny/vscode/wechat/fontconfig）→ 按用途分组的命令行工具（edge/iot/network/android/kdeconnect）→ 自打包客户端（dbeaver-ee/sqlkit/dbx）」排开，新模块就插在对应那一段里。`antigravity-cli.nix` 是最近加的那条：它不取 nixpkgs 的包，只 pin 上游 flat 二进制、装成 `agy` 并关掉自更新（见 [自打包软件](../apps/custom-packaged-software.md)）；前一条 `cny.nix` 不装包，只挂 `~/.local/bin/cny-rate` 与 pi 的 `cny-cost` 扩展两条软链（汇率换算，被 claude 状态栏和 pi footer 共用，见 [图形应用](../apps/desktop-applications.md)）。Nix **不会自动发现** `modules/home/*.nix`——写文件不等于启用，忘了登记的表现是「文件写了但毫无反应」（同 [快速上手](../quickstart.md) 的登记表）。

## 两层 `stateVersion`

`hosts/nixos-adol/default.nix` 有 `system.stateVersion = "26.05"`，`home/keith/default.nix` 有 `home.stateVersion = "26.05"`。**两个是独立语义**：前者管 NixOS 模块的状态迁移（数据库 schema、默认值变更），后者管 HM 的。升级 nixpkgs 时都不要改——改了等于宣布"这台机器是从那个版本全新安装的"，会触发不该触发的迁移。

## 加模块 / 加 input 的清单

1. 新系统模块 → 写进 `hosts/nixos-adol/default.nix` 的 `imports`。
2. 新 home 模块 → 写进 `home/keith/default.nix` 的 `imports`。
3. 新 input → `flake.nix` 的 `inputs`，并把 follows 决定与理由写进注释；若模块要用它，两边 `specialArgs` 都要传。
4. 要让它立刻生效而不动别的输入：`nix flake update <input>`（`nu` 不带参数会动所有输入，含 unstable）。

## 相关内容

- [主机层：nixos-adol 的引导、网络与用户](host-configuration.md) —— `hosts/nixos-adol` 承担的具体内容
- [包源与二进制缓存](../mechanisms/package-sources-and-caches.md) —— `pkgsUnstable` 与 substituter 的完整规则
- [构建、更新与回滚](../operations/build-update-and-rollback.md) —— 三种升级粒度与 `--impure`
