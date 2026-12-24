{ pkgs, lib, ... }:

let
  version = "1.4.319";

  orca = pkgs.stdenv.mkDerivation {
    pname = "orca-ide";
    inherit version;

    # Orca 是 stablyai/orca 的 Electron AI agent IDE。nixpkgs 里的 `orca` 是 GNOME 屏幕阅读器，
    # 不是这个软件。按已有 Electron deb 打包方式（clash-party / t3code）解包官方 amd64 deb。
    # 升级：改 version 与 hash；hash 用 `nix hash file --sri orca.deb` 计算。
    src = pkgs.fetchurl {
      url = "https://github.com/stablyai/orca/releases/download/v${version}/orca-ide_${version}_amd64.deb";
      hash = "sha256:0b55cd3bb0f9f0844647f453c71f4dbbb05c80fb808c5e8b47986685e4ea5a51";
    };

    nativeBuildInputs = [
      pkgs.dpkg
      pkgs.autoPatchelfHook
      pkgs.makeWrapper
    ];

    buildInputs = [
      pkgs.alsa-lib
      pkgs.at-spi2-atk
      pkgs.at-spi2-core
      pkgs.cairo
      pkgs.cups
      pkgs.dbus
      pkgs.expat
      pkgs.gdk-pixbuf
      pkgs.glib
      pkgs.gtk3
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
      pkgs.libxrandr
      pkgs.libxscrnsaver
      pkgs.libxshmfence
      pkgs.libxtst
      pkgs.nspr
      pkgs.nss
      pkgs.pango
      pkgs.stdenv.cc.cc.lib
      pkgs.systemd
      pkgs.util-linux
      pkgs.vulkan-loader
    ];

    unpackPhase = ''
      runHook preUnpack
      dpkg-deb --fsys-tarfile "$src" | tar -x --no-same-owner --no-same-permissions
      runHook postUnpack
    '';

    dontStrip = true;

    # bundle 内带给 musl 发行版的预编译 .node 模块；原生目标为 glibc。
    autoPatchelfIgnoreMissingDeps = [ "libc.musl-x86_64.so.1" ];

    installPhase = ''
      runHook preInstall

      mkdir -p $out/opt/Orca
      cp -a opt/Orca/. $out/opt/Orca/
      chmod -R u+w $out/opt/Orca

      # Nix store 只读：不保留 updater 配置，也绝不保留 deb 的 SUID chrome-sandbox。
      rm -f $out/opt/Orca/resources/app-update.yml
      rm -f $out/opt/Orca/chrome-sandbox

      mkdir -p $out/share
      cp -a usr/share/icons $out/share/
      cp -a usr/share/applications $out/share/

      runHook postInstall
    '';

    postFixup = ''
      makeWrapper $out/opt/Orca/resources/bin/orca-ide $out/bin/orca-ide \
        --prefix PATH : ${
          lib.makeBinPath [
            pkgs.git
            pkgs.gh
            pkgs.xdotool
            pkgs.xclip
            pkgs.xvfb
            pkgs.python3
          ]
        }

      substituteInPlace $out/share/applications/orca-ide.desktop \
        --replace-fail "/opt/Orca/orca-ide" "$out/opt/Orca/orca-ide"
    '';

    meta = {
      description = "IDE for parallel agentic development";
      homepage = "https://orca.dev";
      license = lib.licenses.mit;
      platforms = [ "x86_64-linux" ];
      mainProgram = "orca-ide";
    };
  };
in
{
  home.packages = [ orca ];
}
