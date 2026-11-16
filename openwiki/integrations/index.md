# 文件

- [本地服务：docker compose 后端与 ollama 本地推理](local-services-and-llm.md) - 常驻后端为什么走 deploy/ 的 compose 而不是 NixOS service、compose 与 scripts 的统一约定（回环绑定、仓库外数据目录、镜像前缀、钉版本）、bind mount 的 uid 属主坑，以及 ollama 反向选择 NixOS 模块的理由（ROCm 设备权限、rocmOverrideGfx、DynamicUser）。核心取舍是"服务在 docker、推理在 NixOS"。
