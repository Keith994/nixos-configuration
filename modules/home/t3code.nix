{ pkgs, pkgsUnstable, ... }:

let
  version = "0.1.12";

  # T3 Code（t3.codes，coding agent 的桌面 GUI，Electron 44）。
  #
  # 为什么不直接用 `pkgsUnstable.t3code`：nixpkgs（26.05 / nixos-unstable / master 都一样）
  # 仍停在 0.1.8，而那条路是**从源码**构建 —— fetchPnpmDeps 要重拉整个 pnpm store（本机实测
  # 一次 45 分钟），再 pnpm install + TS/Electron 打包；resource-monitor 那个 sidecar 还要
  # cargo vendor（daemon 没有代理，static.crates.io 直接读超时）。
  #
  # 所以这里干脆 pin 上游官方的 Linux deb：里面已经带了 Electron 运行时、app.asar、
  # node-pty 等原生模块，以及 resource-monitor / browser-secret 两个 sidecar，只需
  # dpkg 解包 + autoPatchelf 把 glibc 依赖链到 store 里的库。升版本 = 改 version + hash：
  #
  #   curl -L -o t3.deb https://github.com/pingdotgg/t3code/releases/download/v0.1.12/T3-Code-0.1.12-amd64.deb
  #   nix hash file --sri t3.deb
  t3code = pkgs.stdenv.mkDerivation {
    pname = "t3code";
    inherit version;

    src = pkgs.fetchurl {
      url = "https://github.com/pingdotgg/t3code/releases/download/v${version}/T3-Code-${version}-amd64.deb";
      hash = "sha256-wco+ZW4SuhA3dRPpu+IKURJUDNqWAeIccLhbp8U/Gyk=";
    };

    nativeBuildInputs = [
      pkgs.dpkg
      pkgs.autoPatchelfHook
      pkgs.copyDesktopItems
      pkgs.makeWrapper
    ];

    # electron 的 NEEDED 清单照抄 nixpkgs 的 electron 二进制包装（gtk3/gtk4 只是 buildInputs，
    # 真正的运行库在下面的列表里）；libstdc++ 给 node-pty 的 prebuild，libsecret 给 keyring。
    buildInputs = [
      pkgs.alsa-lib
      pkgs.at-spi2-atk
      pkgs.cairo
      pkgs.cups
      pkgs.dbus
      pkgs.expat
      pkgs.gdk-pixbuf
      pkgs.glib
      pkgs.gsettings-desktop-schemas
      pkgs.gtk3
      pkgs.gtk4
      pkgs.libdrm
      pkgs.libgbm
      pkgs.libGL
      pkgs.libnotify
      pkgs.libpulseaudio
      pkgs.libsecret
      pkgs.libx11
      pkgs.libxcb
      pkgs.libxcomposite
      pkgs.libxdamage
      pkgs.libxext
      pkgs.libxfixes
      pkgs.libxkbcommon
      pkgs.libxkbfile
      pkgs.libxrandr
      pkgs.libxshmfence
      pkgs.nspr
      pkgs.nss
      pkgs.pango
      pkgs.pciutils
      pkgs.pipewire
      pkgs.speechd-minimal
      pkgs.stdenv.cc.cc.lib
      pkgs.systemd
      pkgs.vulkan-loader
    ];

    # deb 是 ar 包，stdenv 默认的解包器不认识；dpkg-deb 只负责把 data.tar.xz 吐出来。
    unpackPhase = ''
      runHook preUnpack
      dpkg-deb --fsys-tarfile "$src" | tar -x --no-same-owner --no-same-permissions
      runHook postUnpack
    '';

    # 200MB 的 Electron 二进制，strip 一遍只是白等时间。
    dontStrip = true;

    # app.asar.unpacked 里带了给 musl 发行版用的 koffi / ffi-rs 预编译模块（本机是 glibc，
    # 根本不会加载它们），autoPatchelf 找不到 libc.musl-x86_64.so.1 是预期现象。
    autoPatchelfIgnoreMissingDeps = [ "libc.musl-x86_64.so.1" ];

    installPhase = ''
      runHook preInstall

      # Electron 按 exe 所在目录找 resources/，所以保持 bundle 布局；只把 deb 里那个
      # 带空格的 "T3 Code (Beta)" 目录名改成 t3code，免得 wrapper / 路径一路要转义。
      mkdir -p $out/opt/t3code
      cp -a "opt/T3 Code (Beta)/." $out/opt/t3code/
      chmod -R u+w $out/opt/t3code

      # store 只读，electron-updater 的自更新必然失败，删掉配置省得它每次去试。
      rm -f $out/opt/t3code/resources/app-update.yml

      mkdir -p $out/share/icons
      cp -a usr/share/icons/hicolor $out/share/icons/

      runHook postInstall
    '';

    # 和 nixpkgs 那个 wrapper 对齐：coding agent 的 CLI（git/gh/codex）必须在 PATH 上，
    # T3 Connect 用 store 里的 cloudflared 而不是运行时下载。
    postFixup = ''
      makeWrapper $out/opt/t3code/t3code $out/bin/t3code \
        --prefix PATH : ${
          pkgs.lib.makeBinPath [
            pkgs.git
            pkgs.gh
            pkgsUnstable.codex
          ]
        } \
        --set-default T3CODE_CLOUDFLARED_PATH ${pkgs.lib.getExe pkgs.cloudflared}
    '';

    desktopItems = [
      (pkgs.makeDesktopItem {
        name = "t3code";
        desktopName = "T3 Code (Beta)";
        comment = "Desktop GUI for coding agents";
        exec = "t3code %U";
        terminal = false;
        icon = "t3code";
        startupWMClass = "com.t3tools.T3Code";
        categories = [ "Development" ];
        mimeTypes = [
          "x-scheme-handler/t3code"
          "x-scheme-handler/t3code-dev"
        ];
      })
    ];

    meta = {
      description = "Desktop GUI for coding agents";
      homepage = "https://t3.codes";
      downloadPage = "https://t3.codes/download";
      changelog = "https://github.com/pingdotgg/t3code/releases/tag/v${version}";
      license = pkgs.lib.licenses.mit;
      sourceProvenance = [ pkgs.lib.sourceTypes.binaryNativeCode ];
      platforms = [ "x86_64-linux" ];
      mainProgram = "t3code";
    };
  };
in
{
  home.packages = [ t3code ];
}
