{ pkgs, ... }:

let
  # Clash Party —— mihomo-party-org/clash-party，Electron + Mihomo 的图形客户端。
  # nixpkgs 26.05 / unstable 都没有这个包，所以固定上游 amd64 DEB；GPL-3.0，
  # 不需要加入 unfree 白名单。内置更新器不能替换只读的 Nix store，升级时改这里的
  # version + hash 后 rebuild。
  clash-party = pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
    pname = "clash-party";
    version = "2.0.5";

    src = pkgs.fetchurl {
      url = "https://github.com/mihomo-party-org/clash-party/releases/download/v${finalAttrs.version}/clash-party-linux-${finalAttrs.version}-amd64.deb";
      hash = "sha256:277a9cd9d41c946dc1a1b52231a6b32d88fd874d041371518f7da02874b4cdc6";
    };

    nativeBuildInputs = [
      pkgs.dpkg
      pkgs.autoPatchelfHook
      pkgs.makeWrapper
    ];

    # Electron 运行时依赖，加上上游 pacman 包声明里的 libnotify / libsecret / libXtst。
    buildInputs = [
      pkgs.alsa-lib
      pkgs.at-spi2-core
      pkgs.cairo
      pkgs.cups
      pkgs.dbus
      pkgs.expat
      pkgs.glib
      pkgs.gtk3
      pkgs.libdrm
      pkgs.libnotify
      pkgs.libsecret
      pkgs.libxcb
      pkgs.libxkbcommon
      pkgs.mesa
      pkgs.nspr
      pkgs.nss
      pkgs.pango
      pkgs.stdenv.cc.cc.lib
      pkgs.systemd
      pkgs.util-linux
      pkgs.libX11
      pkgs.libXScrnSaver
      pkgs.libXcomposite
      pkgs.libXdamage
      pkgs.libXext
      pkgs.libXfixes
      pkgs.libXrandr
      pkgs.libXtst
    ];

    # ANGLE 在运行时 dlopen 原生 libEGL.so.1，不在 ELF 的 NEEDED 里。
    # 给主程序和内置的 ANGLE 动态库都补搜索路径，保留原有库的优先级。
    appendRunpaths = [ "${pkgs.lib.getLib pkgs.libglvnd}/lib" ];

    dontConfigure = true;
    dontBuild = true;
    dontStrip = true;
    sourceRoot = ".";

    unpackPhase = ''
      runHook preUnpack
      dpkg-deb -x ${finalAttrs.src} .
      runHook postUnpack
    '';

    installPhase = ''
      runHook preInstall

      mkdir -p $out/opt $out/bin $out/share
      cp -r opt/clash-party $out/opt/
      cp -r usr/share/* $out/share/

      # 上游 postinst 会把 chrome-sandbox 和三个 Mihomo core 设成 setuid；NixOS
      # 的提权入口应由 security.wrappers / systemd 声明，不能把发布脚本照搬进
      # 用户 profile。删掉不可用的 SUID helper，让 Electron 回退到 user namespace
      # sandbox；Mihomo core 保持普通用户权限，因此这里只提供 mixed-port / 系统代理，
      # 不自动赋予 TUN 所需的 CAP_NET_ADMIN。
      rm -f $out/opt/clash-party/chrome-sandbox

      makeWrapper $out/opt/clash-party/mihomo-party $out/bin/mihomo-party \
        --set ELECTRON_OZONE_PLATFORM_HINT auto \
        --prefix PATH : ${pkgs.lib.makeBinPath [
          pkgs.wl-clipboard
          pkgs.xdg-utils
        ]}
      ln -s mihomo-party $out/bin/clash-party

      # electron-builder 的 DEB 可能写入 /opt 下的绝对 Exec；profile 里统一走 wrapper。
      sed -i 's|^Exec=.*|Exec=mihomo-party %U|' \
        $out/share/applications/mihomo-party.desktop

      runHook postInstall
    '';

    meta = with pkgs.lib; {
      description = "Electron-based Mihomo GUI";
      homepage = "https://github.com/mihomo-party-org/clash-party";
      downloadPage = "https://github.com/mihomo-party-org/clash-party/releases";
      changelog = "https://github.com/mihomo-party-org/clash-party/releases/tag/v${finalAttrs.version}";
      sourceProvenance = with sourceTypes; [ binaryNativeCode ];
      license = licenses.gpl3Only;
      platforms = [ "x86_64-linux" ];
      mainProgram = "mihomo-party";
    };
  });
in
{
  home.packages = [ clash-party ];
}
