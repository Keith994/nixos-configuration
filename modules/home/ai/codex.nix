{ pkgs, ... }:

let
  # codex（OpenAI 官方 coding agent）：走「Sign in with ChatGPT」，吃的是 Plus 订阅额度，
  # 不需要 API key、也不按量计费 —— 想在 Claude Code 之外用 GPT 侧模型，这是唯一合规路径
  # （Claude Code 只能接 Anthropic Messages 协议的端点，ChatGPT Plus 没有这种出口）。
  #
  # 固定 OpenAI 官方 Linux x86_64 musl 预编译包，升版只更新版本和归档哈希，不编译 Rust。
  #
  # `codex login` 之后凭证写 `~/.codex/auth.json`，模型 / 审批模式等偏好写
  # `~/.codex/config.toml` —— 两者都是仓库外的运行态（auth.json 含 token），不进版本库、
  # 也不由 HM 管；换机器重跑一次 `codex login` 即可。
  # 和 pi 一样，它读项目根的 AGENTS.md，不需要额外配置就能吃上本仓库的约定。
  codexPackage = pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
    pname = "codex";
    version = "0.179.0";

    src = pkgs.fetchurl {
      url = "https://github.com/openai/codex/releases/download/rust-v${finalAttrs.version}/codex-package-x86_64-unknown-linux-musl.tar.gz";
      hash = "sha256-QVvdEVKZm21Uw2mG+48Lb88O1t/R/eq28xNyc88es88=";
    };

    dontUnpack = true;
    dontBuild = true;
    # 保留官方包的相对目录和二进制，Codex 会按此布局找辅助程序和资源。
    dontFixup = true;
    installPhase = ''
      runHook preInstall
      mkdir -p "$out"
      tar -xzf "$src" -C "$out"
      chmod 0755 "$out/bin/codex" "$out/bin/codex-code-mode-host" "$out/codex-path/rg"
      for helper in "$out/codex-resources/bwrap" "$out/bin/codex-exec-server"; do
        if [ -f "$helper" ]; then
          chmod 0755 "$helper"
        fi
      done
      runHook postInstall
    '';

    meta.platforms = [ "x86_64-linux" ];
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
