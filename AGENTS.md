# nix-config 仓库指南

单机 NixOS + home-manager flake：`nixosConfigurations.nixos-adol`，主机名 `adol`，用户 `keith`，`x86_64-linux`，stateVersion `26.11`。桌面默认 niri + Noctalia，Umbriel 是可选测试会话。仓库须位于 `~/nix-config`，多条 out-of-store 链使用该绝对路径。

**修改配置即可，说明改动范围和后续动作，不用验证。** 修改 `dotfiles/nvim/` 前另读该目录的 `AGENTS.md`；其他目录如有更具体的指南也遵循之。

## 按需查阅

原指南完整保留在 `AGENTS.reference.md`，包含模块清单、挂载方式、DSH 和 38 项详细陷阱及历史排障记录。仓库其他文件中指向 `AGENTS.md` 旧章节或第 8 节编号的引用，请到该参考文件按原编号查找。**涉及具体组件时先按关键词查相关段落**；其中历史版本与运行态可能过时，以当前配置和源码为准，不要盲目照抄。OpenWiki 仅在需要架构证据、源码不足或用户要求时检索；无检索工具时从 `openwiki/quickstart.md` 按需进入，源码为准。

## 结构与约定

- `flake.nix` 为入口；`hosts/nixos-adol/` 是系统装配与硬件，`home/keith/default.nix` 是用户装配；`modules/nixos/`、`modules/home/` 分别放系统和用户模块，`modules/home/ai/` 放 AI 工具；`dotfiles/` 存应用配置。
- 新模块必须在对应 host 或 home 的 `imports` 注册；加包优先 `programs.*`，否则 `home.packages` / `environment.systemPackages`。Nix 用 2 空格、nixfmt-rfc-style；中文注释解释原因。不要随意修改硬件配置或更新 `flake.lock`。
- 私密及本机文件不入库：包括 `~/.ai-api.zsh`、`~/.config/git/local.conf`、`~/.config/nixos/extra-hosts`、`dotfiles/nvim/lua/plugins/dbs_url/`；新增同类仓库内文件时补 `.gitignore`。不要把仓库外文件内容写入公开文档。
- 本地常驻后端使用 `deploy/<服务>/docker-compose.yml` 和 `scripts/<服务>.sh`，不新增 NixOS `services.*`：端口仅绑定 `127.0.0.1`，数据在 `~/data/<服务>/`，`restart: unless-stopped`，镜像用 `docker.m.daocloud.io/` 前缀。
- 提交若经用户授权，应保持单一主题，不混入无关的 `flake.lock` 更新。

## 生效方式

- `nvim`、`ghostty`、`foot`、`kitty`、`niri`、`yazi`、`umbriel` 整目录 out-of-store 链接；`mpv` 两个配置、Claude 状态栏和 cny 脚本为单文件链接，不必 rebuild。foot 要重启 server；kitty 可重载；会话环境变量需重开会话。
- `fontconfig`、`noctalia/config.toml`、`tmux`、Rime 及 Nix 模块通过 store、构建期读取或 activation 部署，改动需 rebuild 才生效。Rime 必须保留 activation 可写复制和清理 `build/default.yaml` 的逻辑：store 的 mtime 和只读性不适合 librime。
- Noctalia 会写穿多个 out-of-store 目录，生成主题按具体路径忽略，**不要**用 `**/noctalia*` 之类宽泛规则；全新 clone 后需先运行主题以生成 include 目标。`dotfiles/ghostty/config` 仍跟踪；Starship 改跟踪的 `dotfiles/starship/starship.toml.orig`，运行文件由 activation 缺失时播种，勿覆盖主题注入内容。Noctalia 的 state 设置优先于仓库默认值。

## 高风险约束

- 所有 flake 求值、构建和切换需 `--impure`：`networking.extraHosts` 读取仓库外的 `~/.config/nixos/extra-hosts`；锁文件更新不需要。常用命令见下方。
- `noctalia`、`ghostty`、`umbriel`、`luciole`、`nix-cachyos-kernel`、`nixpkgs-unstable` 不要随意加 nixpkgs follows；Zen browser 的 nixpkgs 和 home-manager follows 均需保留。单包 unstable 使用独立 `pkgsUnstable`，不要全局 overlay 或开启 `allowUnfree = true`。
- 系统唯一 swap 是 zram，磁盘无 swap 是有意设计，不要为此改分区。CachyOS 内核使用 `overlays.pinned`，不要换 `overlays.default`；缓存与 daemon 网络限制详见参考指南。
- 常驻代理仅 Clash Party，mixed-port `10800`；其他前端是备选，勿同时启动。SmartDNS 的 TCP/UDP 均仅绑 `127.0.0.1:53`；Tailscale 的 `--accept-dns=false` 是必要的仓库外运行态设置。
- 微信的 `QT_IM_MODULE=fcitx` 只设在其 wrapper，不要全局设置；系统 `environment.pathsToLink` 保留 `/share/fcitx5`。niri ScreenCast 仅按接口指定 wlr，勿强制覆盖整个 portal 列表。字体 family 必须已安装，fontconfig 规则保留 `qual="first"` 和中文组先于拉丁组。
- DSH 使用 fnm 的官方 Node 和专门的 `pnpmOnly`，不要替换成 nixpkgs Node 或普通 pnpm；升级 runtime 时检查插件 peer 兼容性。`dsh web` 由 user systemd 管理，避免再启动一个占用 3080 的服务；用 `dsh-web-url` 获取当前 URL。插件和 profile 是仓库外运行态。
- Rust 工具链由 rustup 管理，不与 nixpkgs rustc/cargo 并装；多版本 Python 用 uv，勿在 `home.packages` 堆多个 python。`pnpm_10` 的 insecure 放行是有意选择。

## 常用命令

```bash
sudo nixos-rebuild switch --flake ~/nix-config#nixos-adol --impure
sudo nixos-rebuild build --flake ~/nix-config#nixos-adol --impure
nix flake check ~/nix-config --impure
nix eval .#nixosConfigurations.nixos-adol.config.system.build.toplevel.drvPath --impure
nix flake update --flake ~/nix-config
nixfmt <file.nix>
```

结构性变更（模块、imports、挂载方式或新陷阱）应按 `AGENTS.reference.md` 的 OpenWiki 维护说明手动更新生成文档；纯参数调整不必。OpenWiki 更新会重写下方托管块，更新后检查 diff，避免丢失本仓库的维护说明。

<!-- OPENWIKI:START -->
## OpenWiki

Generated `openwiki/` pages are optional just-in-time context, not startup reading. Use retrieval tools when relevant, or follow `openwiki/quickstart.md` if unavailable; treat source and tests as authoritative. Do not hand-edit generated pages unless explicitly asked. Pages are tracked; runtime state is ignored. See `AGENTS.reference.md` for update procedure and marker precautions.
<!-- OPENWIKI:END -->
