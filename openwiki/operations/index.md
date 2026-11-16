# 文件

- [构建、更新与回滚：日常操作流程](build-update-and-rollback.md) - 从改一行配置到生效的完整路径：eval 快速回归、build 与 switch 的分工、--impure 为什么是必需的、别名里代理只覆盖客户端的原因、flake 输入的三种升级粒度（全量 / 单输入 / 只动 nixpkgs）、代际回滚的窗口，以及哪些状态 rebuild 根本管不到（rustup、npm 全局、dsh 插件、mason、noctalia 的 state 层）。
- [陷阱索引：症状、根因与定位手法](known-pitfalls.md) - 按症状索引这台机器的坑：静默回退类（starship 落点、字体 family、locale）、改完不生效类（HM 会话变量、foot server、noctalia state 层、rime mtime）、求值失败类（--impure、unfree/insecure）、外部网络类（GitHub Releases、代理只作用于客户端、path-info 误报）。每条都给一条能跑的定位命令。
