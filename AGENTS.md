# nix-config 仓库指南

单机 flake，仓库须在 `~/nix-config`。**只改配置，说明范围和生效动作，不用验证。**

- 涉及具体组件，先按关键词查 `AGENTS.reference.md`（含维护约束、生效方式、命令、旧章节和陷阱编号），只读相关段落，以当前源码为准。修改 `dotfiles/nvim/` 前另读其 `AGENTS.md`；其他子目录同理。
- 系统、用户模块分别在 `hosts/nixos-adol/`、`home/keith/default.nix` 的 `imports` 注册。优先 `programs.*`，否则用 `home.packages` 或 `environment.systemPackages`。Nix 用两空格和 nixfmt-rfc-style，中文注释解释原因。
- flake 求值、构建、切换都要 `--impure`（锁文件更新除外）。生效命令：`sudo nixos-rebuild switch --flake ~/nix-config#nixos-adol --impure`。不要顺手改硬件配置或 `flake.lock`；提交需授权且只含一个主题。
- 密钥和本机私有文件不入库；新增同类路径补 `.gitignore`。公开文档只写仓库外文件的路径，不写内容。
- 新增常驻后端用 `deploy/<服务>/docker-compose.yml` 和 `scripts/<服务>.sh`：仅绑定回环、数据在 `~/data/<服务>/`、`restart: unless-stopped`、镜像走 `docker.m.daocloud.io/`。
- 模块、imports、挂载方式或新陷阱有变化时，按参考指南末尾流程更新相关 OpenWiki 页，保留本仓库的维护说明；纯参数调整不必。

<!-- OPENWIKI:START -->
## OpenWiki

按需从 `openwiki/quickstart.md` 检索；源码为准。生成页勿手改，维护流程见 `AGENTS.reference.md`。
<!-- OPENWIKI:END -->
