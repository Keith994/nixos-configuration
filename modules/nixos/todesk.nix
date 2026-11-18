{ pkgs, ... }:

let
  # ToDesk —— 闭源远程桌面（unfree，只有 x86_64-linux）。和其它上游 deb 包（flclash.nix /
  # dbx.nix / sqlkit.nix）一样自己 pin，但这里的理由不是「nixpkgs 没有」：
  # 26.05 里**有** `pkgs.todesk`，只是锁在 **4.7.2.0（2024-02）**。那个版本的被控端只会抓
  # X11 画面，而本机是 niri / Wayland —— 远控进来只会看到黑屏（上游 FAQ 也明写 Linux 被控
  # 必须 X11 桌面）。5.x 起才有 Wayland 支持（https://update.todesk.com/linux/uplog.html，
  # 5.2.3.0 / 2026-11-12 那条「新增 Wayland 桌面环境支持」），所以取新 deb 自己包。
  #
  # 下载说明：上游是腾讯 EdgeOne 挡在前面，**只认浏览器 UA** —— curl / nix fetcher 用默认
  # UA 拿到的是 985 字节的 JS 挑战页（HTTP 200，别被状态码骗了）。所以下面 fetchurl 里带了
  # `curlOptsList = [ "-A" ... ]`。升级 = 改 version 再用同一个 UA 的 curl 下载算 hash：
  #   curl -A 'Mozilla/5.0 ... Chrome/131.0.0.0 Safari/537.36' -o t.deb \
  #     https://dl.todesk.com/linux/todesk-vX.Y.Z.W-amd64.deb
  #   sha256sum t.deb   # 再 nix hash convert --hash-algo sha256 --to sri <hex>
  #
  # 布局照抄 nixpkgs 那份（`pkgs/by-name/to/todesk/package.nix`）：deb 里的
  # `/opt/todesk/bin` 必须留在原位置被 bwrap 绑进 FHS 环境，不能挪进 $out/lib ——
  # 三个主程序的 RPATH 都是 `$ORIGIN`，它们按「exe 同目录」找 libzrtc.so / libstdc++.so.6。
  todesk-unwrapped = pkgs.stdenv.mkDerivation (finalAttrs: {
    pname = "todesk-unwrapped";
    version = "5.2.3.0";

    src = pkgs.fetchurl {
      url = "https://dl.todesk.com/linux/todesk-v${finalAttrs.version}-amd64.deb";
      hash = "sha256-KLGp/RD0hCASYS5JSJqmSPHfoK3lVQDamMN9UEUBPEo=";
      curlOptsList = [
        "-A"
        "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
      ];
    };

    nativeBuildInputs = [ pkgs.dpkg ]; # NixOS 上没有 dpkg，只有它会解 deb

    unpackPhase = ''
      runHook preUnpack
      dpkg -x $src ./todesk-src
      runHook postUnpack
    '';

    installPhase = ''
      runHook preInstall
      mkdir -p "$out/lib"
      cp -r todesk-src/* "$out"

      # 托盘图标：deb 自己不带 appindicator（Ubuntu 上是从 apt 依赖来的），换成 nixpkgs 的
      # libayatana-appindicator3.so.1，**文件名必须保持** —— ToDesk 按这个名字 dlopen。
      cp "${pkgs.libayatana-appindicator}/lib/libayatana-appindicator3.so.1" \
        "$out/opt/todesk/bin/libappindicator3.so.1"

      mv "$out/opt/todesk/bin" "$out/bin"

      # 这两个是 deb 随 GUI 带的私有库，版本之间不一定都有，缺了就跳过。
      for lib in libmfx.so.1 libglut.so.3; do
        if [ -e "$out/bin/$lib" ]; then
          cp "$out/bin/$lib" "$out/lib"
        fi
      done

      # bwrap 的 `--tmpfs /opt/todesk` 要求这几个挂载点先存在（bind 的源目录由
      # services.todesk 的 StateDirectory 建）。
      mkdir -p "$out/opt/todesk/config" "$out/opt/todesk/bin"

      # desktop 项**不在这里写**：buildFHSEnv 的 $out 里只有 bin/todesk，不透传 share/ ——
      # 写在这儿的 .desktop 永远不会进 profile（改前就是这么静默丢掉的）。desktop 项与
      # 图标现在由下面模块里的 makeDesktopItem + todeskIcons 提供。
      runHook postInstall
    '';
  });

  # 图标：deb 自己带 hicolor 全档，但落在 $out/usr/share/icons（注意是 `usr/share`，
  # 不是 `share`）—— 只把这一级软链出来，免得顺带把它的 bin/ 塞进 PATH。
  todeskIcons = pkgs.runCommandLocal "todesk-icons" { } ''
    mkdir -p $out/share
    ln -s ${todesk-unwrapped}/usr/share/icons $out/share/icons
  '';

  # desktop 项**不照抄 deb 那份**：它的 Exec 写死了
  # `env LIBVA_DRIVER_NAME=iHD LIBVA_DRIVERS_PATH=/opt/todesk/bin GDK_BACKEND=x11`，
  # 而 iHD 是 **Intel** 的 VA-API 驱动，本机是 AMD 8945H（Radeon 780M / radeonsi），
  # 强制 iHD 会让硬解直接失败（Arch 用户踩过同一个坑）。所以自己写一份，
  # 环境变量交给 mesa / libva 自己按 GPU 选。
  todeskDesktop = pkgs.makeDesktopItem {
    name = "todesk";
    desktopName = "ToDesk";
    genericName = "ToDesk Remote Control Software";
    comment = "ToDesk远程控制软件";
    exec = "todesk";
    icon = "todesk";
    categories = [ "Network" ];
    terminal = false;
  };

  # FHS 沙箱：ToDesk 是通用发行版二进制，路径按 /opt/todesk、/etc/todesk 硬编码，
  # 不走 FHS 根本起不来。三处 bind 都是必需的：
  #   - /opt/todesk/config 与 /etc/todesk 都指向 /var/lib/todesk（service 往 /etc/todesk 写
  #     uuid，GUI 读写 /opt/todesk/config/config.ini，两边要看到同一份；软链不行，只能 bind）；
  #   - /opt/todesk/bin 指向解包后的 bin。
  # deb 里那个 /opt/todesk/lib（libpipewire + 几个 libxcb-*）**不用**：RPATH 只有 $ORIGIN，
  # 那个目录压根不在搜索路径里 —— Ubuntu 上这些是靠 apt 依赖装到 /usr/lib 的。这里由
  # targetPkgs 里的 pipewire / xorg.xcbutil* 提供。
  todesk = pkgs.buildFHSEnv {
    pname = "todesk";
    inherit (todesk-unwrapped) version;

    targetPkgs =
      p: with p; [
        todesk-unwrapped

        # 窗口 / 输入 / 渲染（readelf 出来的 NEEDED 逐个对过）
        libx11
        libxext
        libxrandr
        libxi
        libxtst
        libxfixes
        libxcomposite
        libxdamage
        libxxf86vm
        libxcb
        libxcb-util
        libxcb-keysyms
        libxcb-wm
        libGL
        libgbm
        libdrm
        libpng
        cairo
        gtk3
        gdk-pixbuf
        pango
        glib

        # GTK 建 XKB context 要 /usr/share/X11/xkb；FHS 里缺它会在**建窗口之前**就死：
        #   xkbcommon: ERROR: failed to add default include path /usr/share/X11/xkb
        #   (ToDesk:…): Gdk-ERROR **: …: Failed to create XKB context
        # 26.05 里顶层属性叫 `xkeyboard-config`（`xorg.xkeyboardconfig` 不存在）。
        xkeyboard-config
        dbus
        udev
        nss
        nspr

        # 音频（语音通话）与硬件解码
        pulseaudio
        libva

        # Wayland 抓屏走 PipeWire（portal 侧接线见 modules/nixos/niri.nix）
        pipewire

        # service 里要 kill / pgrep，且 deb 的脚本都假设有 bash
        bash
        coreutils
        procps
        kmod
        systemdMinimal
        libz
        glibc
      ];

    extraBwrapArgs = [
      "--tmpfs /opt/todesk"
      "--bind /var/lib/todesk /opt/todesk/config" # 目录先存在，见 services.todesk 的 StateDirectory
      "--bind ${todesk-unwrapped}/bin /opt/todesk/bin"
      "--bind /var/lib/todesk /etc/todesk" # service 把 uuid 写在这儿
    ];

    # 只做入口分派。**不要**照抄 nixpkgs 那份的 LIBVA_DRIVER_NAME=iHD（理由同上面 desktop
    # 文件那段）；GDK_BACKEND=x11 也不用设 —— 这个 GUI 本来就只编了 xcb，niri 会话里走
    # xwayland-satellite。
    #
    # LD_LIBRARY_PATH 那条是必需的：主程序的 RUNPATH 只有 $ORIGIN，而 libzrtc.so
    # （NEEDED libzulerLog.so / libva.so.2 / libmfx.so.1，都在同目录）**连 RUNPATH 都没有**。
    # DT_RUNPATH 不会传给下一级依赖，所以不加这条会报：
    #   /opt/todesk/bin/ToDesk_Service: error while loading shared libraries:
    #     libzulerLog.so: cannot open shared object file: No such file or directory
    # 上游 deb 的 postinst 是把缺的库 **ln -s 进 bin** 来绕的，没管这几个 —— 直接给路径更省事。
    runScript = pkgs.writeShellScript "ToDesk.sh" ''
      export LD_LIBRARY_PATH="/opt/todesk/bin''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
      if [ "''${1-}" = 'service' ]; then
        exec /opt/todesk/bin/ToDesk_Service
      fi
      exec /opt/todesk/bin/ToDesk "$@"
    '';

    meta = {
      description = "Remote Desktop Application";
      homepage = "https://www.todesk.com/linux.html";
      license = pkgs.lib.licenses.unfree; # 闭源二进制；base.nix 的 allowUnfreePredicate 里放了 "todesk"
      platforms = [ "x86_64-linux" ];
      sourceProvenance = [ pkgs.lib.sourceTypes.binaryNativeCode ];
      mainProgram = "todesk";
    };
  };
in
{
  # 被控端守护进程。nixpkgs 这个模块已经处理好了 StateDirectory（0777，GUI 和 root 的
  # service 共用 config.ini）、ProtectSystem=strict 那一套，只要把 package 换成自己 pin 的。
  #
  # 额外补 LogsDirectory：上游把服务日志写到 /var/log/todesk，而 ProtectSystem=strict 会把
  # /var 整个挂成只读，不声明这个目录日志就写不进去。
  #
  # 端口不用动防火墙：ToDesk 靠出站连接中转服务器，不需要入站放行。
  services.todesk = {
    enable = true;
    package = todesk;
  };

  systemd.services.todeskd.serviceConfig.LogsDirectory = "todesk";

  # FHS wrapper（buildFHSEnv）只产出 bin/todesk，share/ 不透传，所以 desktop 项与图标
  # 必须在这里单独挂进 profile（否则 niri / 任何 launcher 里都搜不到 ToDesk）。
  environment.systemPackages = [
    todeskDesktop
    todeskIcons
  ];
}
