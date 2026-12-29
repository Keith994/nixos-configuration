{ pkgs, pkgsUnstable, ... }:

let
  kero = pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
    pname = "kero";
    version = "2.1.36";

    src = pkgs.fetchurl {
      url = "https://github.com/egoist/kero/releases/download/v${finalAttrs.version}/kero_${finalAttrs.version}_amd64.deb";
      hash = "sha256-EWfHXNtMveT986qa99TrHmFcYyTh7/RP4CD7tpXPtpk=";
    };

    nativeBuildInputs = [ pkgs.dpkg ];

    # MyGo 用 dlopen 加载 GTK / WebKitGTK；写入 ELF 的运行时搜索路径，
    # 不设置 LD_LIBRARY_PATH，避免影响 Kero 启动的 shell 和工具。
    runtimeLibraries = with pkgs; [
      atk
      cairo
      fontconfig
      gdk-pixbuf
      glib
      gtk3
      gtk-layer-shell
      harfbuzz
      libayatana-appindicator
      libepoxy
      libsecret
      libsoup_3
      libx11
      pango
      wayland
      webkitgtk_4_1
    ];
    sourceRoot = "unpacked";
    unpackPhase = ''
      runHook preUnpack
      dpkg-deb -x "$src" unpacked
      runHook postUnpack
    '';

    dontConfigure = true;
    dontBuild = true;
    dontPatchELF = true;
    dontStrip = true;

    installPhase = ''
      runHook preInstall

      # 保留主程序、字体和 libghostty-vt.so 的相对位置；桌面和 CLI 共用同一入口。
      mkdir -p "$out/bin" "$out/libexec" "$out/share"
      cp -r opt/kero "$out/libexec/"
      cp -r usr/share/. "$out/share/"

      # 稳定版 patchelf 0.15.2 即使分两步也会把 .dynamic 移进不可写段，
      # 让 glibc 初始化 DT_DEBUG 时崩溃。显式用 unstable 的 0.19.3 保留可写映射。
      patchelf=${pkgsUnstable.patchelf}/bin/patchelf
      "$patchelf" --set-interpreter ${pkgs.stdenv.cc.bintools.dynamicLinker} "$out/libexec/kero/kero"
      "$patchelf" --set-rpath '$ORIGIN:${pkgs.lib.makeLibraryPath finalAttrs.runtimeLibraries}' "$out/libexec/kero/kero"

      ln -s "$out/libexec/kero/kero" "$out/bin/kero"
      substituteInPlace "$out/share/applications/kero.desktop" \
        --replace-fail 'Exec=/opt/kero/kero' "Exec=$out/bin/kero"

      runHook postInstall
    '';

    meta = with pkgs.lib; {
      description = "Terminal app for coding agents";
      homepage = "https://kero.sh/";
      changelog = "https://github.com/egoist/kero/releases/tag/v${finalAttrs.version}";
      license = licenses.mit;
      mainProgram = "kero";
      platforms = [ "x86_64-linux" ];
      sourceProvenance = with sourceTypes; [ binaryNativeCode ];
    };
  });
in
{
  home.packages = [ kero ];
}
