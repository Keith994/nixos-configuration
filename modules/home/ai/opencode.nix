{ inputs, pkgs, ... }:

let
  upstream = inputs.opencode.packages.${pkgs.stdenv.hostPlatform.system}.opencode;
  # v2.4.5 的上游 node_modules 哈希与本机实际构建结果不一致；升级时重新核对。
  nodeModules = upstream.node_modules.override {
    hash = "sha256-mdDpx06d+ua9sjCe5WP1Y+e2CiO0ucWsORkNVeZ/+3g=";
  };
  opencode = upstream.override { node_modules = nodeModules; };
  # Rune 桌面版使用官方预构建 AppImage；CLI 继续单独使用原来的 flake 包。
  desktopVersion = "2.6.6";
  desktopSrc = pkgs.fetchurl {
    url = "https://github.com/anomalyco/opencode/releases/download/v${desktopVersion}/opencode-desktop-linux-x86_64.AppImage";
    sha256 = "8728e03bef567b5059a75d419e6b6bb255c49b5ed818fbfe8ea836616e046586";
  };
  desktopContents = pkgs.appimageTools.extract {
    pname = "opencode-desktop";
    version = desktopVersion;
    src = desktopSrc;
  };
  desktop = pkgs.appimageTools.wrapType2 {
    pname = "opencode-desktop";
    version = desktopVersion;
    src = desktopSrc;
    extraInstallCommands = ''
      install -Dm644 ${desktopContents}/*.desktop $out/share/applications/opencode-desktop.desktop
      substituteInPlace $out/share/applications/opencode-desktop.desktop \
        --replace-fail 'Exec=opencode %u' 'Exec=opencode-desktop %u'
      cp -r ${desktopContents}/usr/share/icons $out/share/
    '';
  };
in
{
  # opencode（anomalyco/opencode）：终端与桌面 AI 编码代理。
  #
  # 包取上游官方 flake 的 `packages.<system>.opencode`（输入在 flake.nix 里，用 tag v2.4.5）。
  # 这套写法与 ghostty.nix / yazi.nix / tmux.nix(herdr) 完全一致：`inputs` 由 flake.nix 的
  # home-manager.extraSpecialArgs 传进来，这里直接取上游 flake 的 outputs。
  # 沿用上游包，仅覆盖 node_modules 的固定输出哈希；该哈希来自本次构建的 got 值，
  # 不能单凭它证明依赖内容可信。其余构建依赖仍使用上游 flake 自己的 nixpkgs。
  home.packages = [
    opencode
    desktop
  ];
}
