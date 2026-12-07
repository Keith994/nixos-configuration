{ inputs, pkgs, ... }:

let
  upstream = inputs.opencode.packages.${pkgs.stdenv.hostPlatform.system}.opencode;
  # v2.4.5 的上游 node_modules 哈希与本机实际构建结果不一致；升级时重新核对。
  nodeModules = upstream.node_modules.override {
    hash = "sha256-mdDpx06d+ua9sjCe5WP1Y+e2CiO0ucWsORkNVeZ/+3g=";
  };
in
{
  # opencode（anomalyco/opencode）：终端 AI 编码代理，和 pi / codex / agy 同类。
  #
  # 包取上游官方 flake 的 `packages.<system>.opencode`（输入在 flake.nix 里，用 tag v2.4.5）。
  # 这套写法与 ghostty.nix / yazi.nix / tmux.nix(herdr) 完全一致：`inputs` 由 flake.nix 的
  # home-manager.extraSpecialArgs 传进来，这里直接取上游 flake 的 outputs。
  # 沿用上游包，仅覆盖 node_modules 的固定输出哈希；该哈希来自本次构建的 got 值，
  # 不能单凭它证明依赖内容可信。其余构建依赖仍使用上游 flake 自己的 nixpkgs。
  home.packages = [
    (upstream.override { node_modules = nodeModules; })
  ];
}
