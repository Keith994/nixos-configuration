{ inputs, pkgs, ... }:

let
  # 固定 Rex Rune 的 Linux 发布二进制，试用时无需本地编译 Rust/Zig 或引入额外缓存。
  rex-rune = pkgs.stdenv.mkDerivation (finalAttrs: {
    pname = "rex-rune";
    version = "0.23.1";

    src = pkgs.fetchurl {
      url = "https://github.com/shuv1337/rex-rune/releases/download/v${finalAttrs.version}/rex-rune-${finalAttrs.version}-x86_64-linux-gnu.tar.gz";
      hash = "sha256-qLi+/YwDNOFLFScAG4VRKQ4SZ/NTApRBKk8tmPp7DDw=";
    };

    nativeBuildInputs = [
      pkgs.autoPatchelfHook
      pkgs.makeWrapper
    ];
    buildInputs = [ pkgs.stdenv.cc.cc.lib ];

    # 这些库由客户端运行时 dlopen，autoPatchelf 不会从 ELF 的直接依赖里找到它们。
    runtimeDependencies = map pkgs.lib.getLib [
      pkgs.fontconfig
      pkgs.libxkbcommon
      pkgs.wayland
      pkgs.libGL
      pkgs.vulkan-loader
      pkgs.libx11
      pkgs.libxcursor
      pkgs.libxi
      pkgs.libxrandr
    ];

    dontBuild = true;
    installPhase = ''
      runHook preInstall

      install -Dm755 bin/rex-rune "$out/bin/rex-rune"
      install -Dm644 resources/dev.shuv.rex-rune.desktop \
        "$out/share/applications/dev.shuv.rex-rune.desktop"
      substituteInPlace "$out/share/applications/dev.shuv.rex-rune.desktop" \
        --replace-fail 'Exec=rex-rune' "Exec=$out/bin/rex-rune"
      for size in 32 128 256; do
        icon="''${size}x''${size}/apps/dev.shuv.rex-rune.png"
        install -Dm644 "resources/icons/$icon" "$out/share/icons/hicolor/$icon"
      done
      install -Dm644 LICENSE "$out/share/licenses/rex-rune/LICENSE"
      cp -r licenses/. "$out/share/licenses/rex-rune/"

      # 告诉客户端由 Nix 管理升级，避免应用尝试替换只读 store 中的二进制。
      install -d "$out/share/rex-rune"
      printf '%s\n' 'channel=nix' > "$out/share/rex-rune/channel"

      runHook postInstall
    '';

    # 仅让 Rex Rune 走 XWayland，绕过原生 Wayland 下 Nvim 普通按键被当作粘贴的问题。
    postFixup = ''
      wrapProgram "$out/bin/rex-rune" --unset WAYLAND_DISPLAY --unset WAYLAND_SOCKET
    '';

    meta = {
      homepage = "https://github.com/shuv1337/rex-rune";
      description = "Native Linux client for Rex";
      mainProgram = "rex-rune";
      platforms = [ "x86_64-linux" ];
    };
  });
in
{
  imports = [ inputs.rex.homeManagerModules.default ];

  # 个人服务只用默认的本机 Unix socket；试用不接管现有 SSH 配置。
  services.rex.enable = true;
  programs.rex.sshGuard = false;
  home.packages = [ rex-rune ];
}
