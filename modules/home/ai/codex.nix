{ pkgs, pkgsUnstable, ... }:

let
  # codex（OpenAI 官方 coding agent）：走「Sign in with ChatGPT」，吃的是 Plus 订阅额度，
  # 不需要 API key、也不按量计费 —— 想在 Claude Code 之外用 GPT 侧模型，这是唯一合规路径
  # （Claude Code 只能接 Anthropic Messages 协议的端点，ChatGPT Plus 没有这种出口）。
  #
  # 沿用 pkgsUnstable 的打包逻辑，只把 Codex 更新到 0.179.0。
  # 这几个值取自 nixpkgs 对该版本的打包记录；避免为一个 CLI 更新整份 unstable 输入。
  # 覆盖后不再命中原版 0.177.4 的缓存，首次构建可能需要编译 Rust。
  #
  # `codex login` 之后凭证写 `~/.codex/auth.json`，模型 / 审批模式等偏好写
  # `~/.codex/config.toml` —— 两者都是仓库外的运行态（auth.json 含 token），不进版本库、
  # 也不由 HM 管；换机器重跑一次 `codex login` 即可。
  # 和 pi 一样，它读项目根的 AGENTS.md，不需要额外配置就能吃上本仓库的约定。
  codexPackage = pkgsUnstable.codex.overrideAttrs (finalAttrs: {
    version = "0.179.0";
    buildCommit = "def35dcf1e9d26e96d542cbe87d9db15d088cb6b";
    src = pkgsUnstable.fetchFromGitHub {
      owner = "openai";
      repo = "codex";
      rev = finalAttrs.buildCommit;
      hash = "sha256-TXyJ7yfTp+hUZq0/7djwULjuhhJlfwqnyLkERGzMG1s=";
    };
    cargoHash = "sha256-eiAMnE6RaK460fMjfj/slbeb/56I/XfQ2gDLvv2NGE0=";
  });

  codexWrapped = pkgs.writeShellScriptBin "codex" ''
    # 从终端、脚本或桌面入口启动时都按当前监听状态注入代理，子进程会继承。
    if ${pkgs.netcat-openbsd}/bin/nc -z -w 1 127.0.0.1 10800 2>/dev/null; then
      export http_proxy="http://127.0.0.1:10800"
      export https_proxy="$http_proxy" all_proxy="$http_proxy"
      export HTTP_PROXY="$http_proxy" HTTPS_PROXY="$http_proxy" ALL_PROXY="$http_proxy"
      export NO_PROXY="localhost,127.0.0.1,::1,192.168.0.0/16,10.0.0.0/8,172.16.0.0/12"
      export no_proxy="$NO_PROXY"
    fi
    exec ${codexPackage}/bin/codex "$@"
  '';
in
{
  home.packages = [ codexWrapped ];
}
