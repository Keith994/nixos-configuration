{ pkgs, ... }:

let
  # FlClash —— chen08209/FlClash，clash-meta（mihomo）系的图形客户端，Flutter + GTK3。
  # gpl3Plus，**不是 unfree**，所以不用动 base.nix 的白名单。
  #
  # 为什么要自己 pin，而不是直接用 `pkgs.flclash`：
  #   - 26.05 里的 `pkgs.flclash` 是 **0.8.92**，而 nixos-unstable 已经把这个包**删了**
  #     （`error: 'flclash' has been removed due to low number of users and lack of
  #     maintenance.`），所以 `pkgsUnstable.flclash` 这条路是死的，也不会再有 backport；
  #   - 上游最新稳定版是 **0.9.5**（0.9.4 只有 `-pre.*` / `-rs.*` 预览 tag，`-rs` 是另一条
  #     Rust 重写的线，别跟；deb 名也从 0.9.4 的 `FlClash-dev-<ver>-…` 改回了 `FlClash-<ver>-…`）。
  # 结论：只能自己解上游 release 的 `.deb`，套路和 dbx.nix / sqlkit.nix 一样。
  #
  # **内置自动更新在这儿用不了**：FlClash 的「检查更新」会去下载新包并替换自身，
  # 而 `$out` 在 nix store 里是只读的（也没法声明式的换一个 store 路径），所以点它
  # 只会失败。升级方式就是改下面的 version + 重新算 hash，再 `nr`。
  #
  # hash 是直接 `sha256sum` 那个 deb 算的：GitHub Releases 里虽有 SHA256SUMS，
  # 但实测是空的，所以以这里的 pin 为准。
  flclash = pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
    pname = "flclash";
    version = "0.9.5";

    src = pkgs.fetchurl {
      url = "https://github.com/chen08209/FlClash/releases/download/v${finalAttrs.version}/FlClash-${finalAttrs.version}-linux-amd64.deb";
      hash = "sha256:360fee8e12d3434d199e773fa3494d064695bbb6b66f3d10bec503017323ffd8";
    };

    nativeBuildInputs = [
      pkgs.dpkg # ar + dpkg-deb 解 deb（NixOS 上没有 dpkg，也别手搓 ar）
      pkgs.autoPatchelfHook
      pkgs.makeWrapper
    ];

    # readelf -d 出来的 NEEDED 就是 Flutter/GTK 那一套：gtk3（连带 gdk / pango /
    # cairo / gdk-pixbuf / harfbuzz / epoxy / glib）、ayatana-appindicator（托盘插件
    # libtray_plugin.so）、libX11、libstdc++。libsecret 不在 NEEDED 里，但
    # flutter_secure_storage 是 dlopen 用的（存订阅 / 口令），所以要进搜索路径，
    # 缺了会在保存凭据时报错而不是启动就崩。
    buildInputs = [
      pkgs.gtk3
      pkgs.glib
      pkgs.libayatana-appindicator
      pkgs.libsecret
      pkgs.stdenv.cc.cc.lib
    ];

    # 唯一缺的依赖是 libdartjni.so 里的 libjvm.so：那是 flutter 的 `jni` 插件，
    # 只给 Android 用，Linux 上没人加载它（没有任何 ELF 的 NEEDED 指向 libdartjni），
    # 为它把一整个 JDK 拖进闭包不值得。
    autoPatchelfIgnoreMissingDeps = [ "libjvm.so" ];

    # 上游打出来的包是 Flutter 的 bundle 布局：可执行文件在 /opt/FlClash，自己带
    # `lib/`（含 libflutter_linux_gtk.so 和一堆插件 .so）和 `data/`，RUNPATH 写的是
    # `$ORIGIN/lib`。autoPatchelf 默认会用 store 路径**覆盖** RUNPATH，那样插件之间那
    # 种「同目录找 libflutter_linux_gtk.so」就断了，所以把 $ORIGIN 补回去。
    appendRunpaths = [
      "$ORIGIN"
      "$ORIGIN/lib"
    ];

    dontConfigure = true;
    dontBuild = true;
    dontStrip = true;
    sourceRoot = ".";

    unpackPhase = ''
      runHook preUnpack
      dpkg-deb -x ${finalAttrs.src} .
      runHook postUnpack
    '';

    # bundle 里的 .so 不是 buildInputs 里的，auto-patchelf 默认只在 --libs 给的目录
    # （store 的 lib）里找，所以显式把 bundle 自带的 lib 目录加进搜索路径。
    preFixup = ''
      addAutoPatchelfSearchPath $out/opt/FlClash/lib
    '';

    installPhase = ''
      runHook preInstall

      # 保持 /opt/FlClash 这个**布局**（而不是拆到 $out/lib 之类的标准位置）：
      # Flutter embedder 是按 exe 所在目录去找 `lib/` 和 `data/` 的，挪走就起不来。
      mkdir -p $out/opt $out/bin
      cp -r opt/FlClash $out/opt/
      chmod +x $out/opt/FlClash/FlClash \
        $out/opt/FlClash/FlClashCore \
        $out/opt/FlClash/FlClashHelperService

      # 真身留在 /opt/FlClash，只有 $out/bin 里那个是 wrapper —— 注意别把两者写成
      # 同一路径：makeWrapper 拿 bash 脚本覆盖 ELF 后 exec 的还是自己，会无限自举
      # （dbx.nix 里踩过）。
      makeWrapper $out/opt/FlClash/FlClash $out/bin/FlClash \
        --prefix LD_LIBRARY_PATH : "$out/opt/FlClash/lib:${pkgs.lib.makeLibraryPath [
          pkgs.gtk3
          pkgs.glib
          pkgs.libayatana-appindicator
          pkgs.libsecret
        ]}"

      install -Dm644 usr/share/applications/FlClash.desktop \
        $out/share/applications/FlClash.desktop

      # deb 只带 128 / 256 两种尺寸的图标（没有矢量图），足够用。
      for s in 128 256; do
        install -Dm644 "usr/share/icons/hicolor/''${s}x''${s}/apps/FlClash.png" \
          "$out/share/icons/hicolor/''${s}x''${s}/apps/FlClash.png"
      done

      runHook postInstall
    '';

    meta = with pkgs.lib; {
      description = "Proxy client based on ClashMeta (mihomo), Flutter + GTK3";
      homepage = "https://github.com/chen08209/FlClash";
      downloadPage = "https://github.com/chen08209/FlClash/releases";
      changelog = "https://github.com/chen08209/FlClash/releases/tag/v${finalAttrs.version}";
      sourceProvenance = with sourceTypes; [ binaryNativeCode ];
      license = licenses.gpl3Plus;
      platforms = [ "x86_64-linux" ];
      mainProgram = "FlClash";
    };
  });
in
{
  home.packages = [ flclash ];

  # 两件事必须知道：
  #
  # 1) **TUN 模式在这套布局下装不起来**。FlClash 开 TUN 时会写
  #    `/etc/systemd/system/flclash-helper.service` 并拉起 FlClashHelperService（root
  #    身份起内核），而 NixOS 的 `/etc` 是只读的、也不能这样临时声明服务，所以那一步
  #    会失败（界面上表现为「failed to launch elevated helper installation」）。
  #    本机的 TUN 一直由 GUI.for.SingBox 负责，FlClash 就按「mixed-port 模式」用：
  #    想让它接管就把混合端口改成 10800（本仓库的代理口径，见 modules/home/shell.nix
  #    的 vpn 别名与 modules/home/noctalia.nix 的 noctalia-proxy），它的默认是 7890。
  #    真需要它的 TUN 就得另写一个 NixOS 服务把 HelperService 声明式地跑起来（尚未做）。
  # 2) 它是 GUI.for.SingBox 的同类替代品，两个**别同时开**（TUN / 路由规则互抢）。
  #    也没进 dotfiles/niri/startup.kdl：按手动工具用，想换掉常驻的那个再改启动项。
}
