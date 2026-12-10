{ pkgs, ... }:

let
  # DBX —— t8y2/dbx，Tauri 2 + Vue 3 + Rust 写的数据库客户端（100+ 种库，外带
  # Kafka / MQTT / Nacos 这类中间件控制台）。Apache-2.0，nixpkgs 里没有。
  #
  # 为什么**不用**上游那个 flake（`github:t8y2/dbx` + `packages.dbx-desktop`）：
  # 那个 derivation 是从源码编的（pnpm 前端 + cargo/tauri 编译 Rust 后端，几百个
  # crate），没有公共缓存的话基本等于本地跑一次完整 Tauri 发布构建。而每个 release
  # 都有现成的 `DBX_<ver>_amd64.deb`，里面就 6 个文件（`usr/bin/dbx` + .desktop +
  # 三个 png），解一层就能用 —— 和 sqlkit.nix / dbeaver-ee.nix 一个套路。
  #
  # 版本 v0.6.79（2026-12-09 的 latest）。
  # hash 是把这个 deb 下载下来算的（GitHub Releases 只给 exe/zip 的 .sig / .sha256，
  # Linux 那三个没有官方校验和），所以以这里的 sha256 pin 为准；升版本改 url + hash 即可。
  dbx-deb = pkgs.fetchurl {
    url = "https://github.com/t8y2/dbx/releases/download/v0.6.79/DBX_0.6.79_amd64.deb";
    hash = "sha256:db3526abf1357355a2b323c31c9e5b0cf796d67919c9a62080ee106014ad9cb7";
  };

  dbx = pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
    pname = "dbx";
    version = "0.6.79";

    src = dbx-deb;

    nativeBuildInputs = [
      pkgs.dpkg # ar + tar 解 deb（NixOS 上没有 dpkg-deb，也别手搓 ar）
      pkgs.autoPatchelfHook
      pkgs.makeWrapper
      pkgs.copyDesktopItems
    ];

    # readelf -d 出来的是标准 Tauri 那套：gtk3 / webkit2gtk-4.1 / javascriptcore-4.1 /
    # soup-3 / gdk-pixbuf / cairo / wayland-client / dbus。列进 buildInputs，patchelf
    # 会把 store 路径写进 ELF 的 RPATH，运行时才解析得到（只靠 wrapper 的
    # LD_LIBRARY_PATH 对 dlopen 的库不够）。
    #
    # libsecret 是额外要的：DBX 把连接口令 / 插件 / AI / SSH 隧道凭据加密后写进
    # `dbx.db`，密钥交给平台的凭据库，Linux 上走 Secret Service（libsecret）。本机
    # 有 gnome-keyring（/run/wrappers/bin/gnome-keyring-daemon），所以 libsecret 在
    # 加载路径上就能直接用；缺了会在写第一个凭据时报错，而不是启动就崩 —— 和
    # dbeaver-ee 里那条 "Unable to load library 'secret-1'" 是同一类问题。
    buildInputs = [
      pkgs.gtk3
      pkgs.webkitgtk_4_1
      pkgs.libsoup_3
      pkgs.libsecret
    ];

    # Tauri 二进制会 dlopen 一些可选库（appindicator、xdotool 之类），缺了不影响
    # 启动，整包放行比逐个补省事（同 sqlkit.nix / dbeaver-ee.nix）。
    autoPatchelfIgnoreMissingDeps = [ "*" ];

    desktopItems = [
      (pkgs.makeDesktopItem {
        name = "dbx";
        exec = "dbx %U";
        icon = "dbx";
        desktopName = "DBX";
        genericName = "Database Management Tool";
        comment = "Open-source database management tool for 100+ databases";
        categories = [
          "Development"
          "Database"
        ];
        startupWMClass = "dbx";
        mimeTypes = [
          "application/sql"
          "x-scheme-handler/dbx"
        ];
        terminal = false;
      })
    ];

    dontConfigure = true;
    dontBuild = true;
    sourceRoot = ".";

    unpackPhase = ''
      runHook preUnpack
      mkdir -p build && cd build
      dpkg-deb -x ${finalAttrs.src} .
      cd usr
      runHook postUnpack
    '';

    installPhase = ''
      runHook preInstall

      mkdir -p $out/bin $out/share
      cp -r bin/* $out/bin/
      cp -r share/* $out/share/

      # 和 sqlkit.nix 同一个坑：deb 里唯一的可执行文件就叫 `dbx`，直接
      # `makeWrapper $out/bin/dbx $out/bin/dbx` 会拿 bash wrapper 覆盖掉 ELF，
      # 而 wrapper 最后一行 `exec .../bin/dbx` 又指向自己 —— 无限自举、CPU 打满、
      # 永远不出窗口。所以真身改名叫 .dbx-wrapped，wrapper 留在 $out/bin/dbx。
      #
      # WEBKIT_DISABLE_DMABUF_RENDERER=1：niri 这类 wlroots 合成器上 WebKitGTK 的
      # DMA-BUF 渲染路径容易白屏（nixpkgs 里的 Tauri 包普遍这么设）。
      mv $out/bin/dbx $out/bin/.dbx-wrapped
      makeWrapper $out/bin/.dbx-wrapped $out/bin/dbx \
        --prefix LD_LIBRARY_PATH : "$out/lib:${
          pkgs.lib.makeLibraryPath [
            pkgs.gtk3
            pkgs.glib
            pkgs.webkitgtk_4_1
            pkgs.libsoup_3
            pkgs.libsecret
          ]
        }" \
        --set WEBKIT_DISABLE_DMABUF_RENDERER 1 \
        --set GDK_BACKEND wayland,x11

      runHook postInstall
    '';

    # 上游 deb 的 .desktop 只有 Categories=Development;（没有 Database，也不带
    # StartupWMClass 之外的东西），这里改用 makeDesktopItem 生成的版本，靠
    # copyDesktopItems 落到 share/applications。图标沿用 deb 里的
    # hicolor/{32,128,256@2}/apps/dbx.png，desktop 里 Icon=dbx 直接命中。

    meta = with pkgs.lib; {
      description = "Open-source database management tool for 100+ databases (Tauri 2)";
      homepage = "https://github.com/t8y2/dbx";
      downloadPage = "https://github.com/t8y2/dbx/releases";
      changelog = "https://github.com/t8y2/dbx/releases/tag/v${finalAttrs.version}";
      sourceProvenance = with sourceTypes; [ binaryNativeCode ];
      license = licenses.asl20;
      platforms = [ "x86_64-linux" ];
      mainProgram = "dbx";
    };
  });
in
{
  # 只装桌面端。另外两样上游是**单独分发**的，这里刻意不装：
  #   - MCP server：官方 install-mcp 脚本解一只原生二进制到 ~/.dbx/bin/dbx-mcp
  #     （不进 store，PATH 由 shell.nix 的 sessionPath 提供；pi 侧配在
  #     ~/.pi/agent/mcp.json）。别再按旧的 npx @dbx-app/mcp-server 写配置。
  #     版本线与桌面端独立，当前 0.4.151；升级 = 从 packages-v<ver> release 下
  #     dbx-mcp-linux-x64-gnu.tar.gz、按同 release 的 SHA256SUMS 校验后替换
  #     ~/.dbx/bin/dbx-mcp，并更新同目录的 .dbx-mcp-version。
  #   - CLI：`npm i -g @dbx-app/cli`（走第 27 条那个用户级 prefix）
  # 内置自动更新在 store 里写不进去，升级靠改上面的 version/hash 再 nr。
  home.packages = [ dbx ];
}
