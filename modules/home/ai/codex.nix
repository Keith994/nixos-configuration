{ pkgsUnstable, ... }:

{
  # codex（OpenAI 官方 coding agent）：走「Sign in with ChatGPT」，吃的是 Plus 订阅额度，
  # 不需要 API key、也不按量计费 —— 想在 Claude Code 之外用 GPT 侧模型，这是唯一合规路径
  # （Claude Code 只能接 Anthropic Messages 协议的端点，ChatGPT Plus 没有这种出口）。
  #
  # 包取自 pkgsUnstable：26.05 停在 0.146.0，unstable 是 0.167.1；这个 CLI 迭代很快，
  # 且同样属于「单个包吃 unstable」（见 AGENTS.md 第 8 节第 17 条），Apache-2.0 不涉 unfree，
  # 产物在 cache.nixos.org 上，不会本地编 Rust。
  #
  # 只装本体：`codex login` 之后凭证写 `~/.codex/auth.json`，模型 / 审批模式等偏好写
  # `~/.codex/config.toml` —— 两者都是仓库外的运行态（auth.json 含 token），不进版本库、
  # 也不由 HM 管；换机器重跑一次 `codex login` 即可。
  # 和 pi 一样，它读项目根的 AGENTS.md，不需要额外配置就能吃上本仓库的约定。
  home.packages = [
    pkgsUnstable.codex
  ];
}
