{
  config,
  pkgs,
  ...
}:

let
  # ───────────── kitty 版本 ─────────────
  # 自己顶上游 Release 的最新版本（当前 v0.51.1，2026-11-23 发布）：
  # 26.05 的 pkgs.kitty 是 0.49.1，nixos-unstable 也只到 0.51.0。
  # 只覆盖 version / src / goModules 三样，nixpkgs 那份 derivation 其余部分（三个 patch、
  # libxkbcommon runtime path、各平台依赖）原样保留 —— 三个 patch 在 0.51.1 上实测仍打得上。
  #
  # 升级步骤（source hash 是 fetchFromGitHub 的递归 hash，等于对解包后的目录 `nix hash path`）：
  #   curl -L -o kitty.tar.gz https://github.com/kovidgoyal/kitty/archive/refs/tags/v<ver>.tar.gz
  #   nix hash path <解包目录>
  # vendorHash 没法离线算准，第一次 build 失败时会在报错里给出 got 值，抄回来即可
  # （nixpkgs 的 goModules 就是 `go mod vendor` 的输出，所以本地跑一遍 vendor 再 hash 也基本一致）。
  version = "0.51.1";
  src = pkgs.fetchFromGitHub {
    owner = "kovidgoyal";
    repo = "kitty";
    tag = "v${version}";
    hash = "sha256-ioQlffhcAJUI78Y+wMfd5q9Uwn19ZeAq8V0qpzo4glA=";
  };

  kitty = pkgs.kitty.overrideAttrs (finalAttrs: prevAttrs: {
    inherit version src;

    goModules = (pkgs.buildGo126Module {
      pname = "kitty-go-modules";
      inherit version src;
      # 换成 0.51.1 的 vendor 树（go.sum 里 klauspost/compress 等升过版，沿用旧 hash 必然不符）
      vendorHash = "sha256-fur8v4/MaorI7oPgzAUOD3TLIu2dNi3zZY60dL1gUoY=";
    }).goModules;
  });
in
{
  # 刻意**不用** programs.kitty 模块：它（HM 26.05 的 programs/kitty.nix）会无条件写
  # ~/.config/kitty/kitty.conf，和下面「整目录 out-of-store 软链」直接冲突。
  # zsh 的 shell 集成也不需要它 —— kitty 自己通过 ZDOTDIR 注入，不往 .zshrc 写东西。
  # 所以这里只装包、手管配置（和 ghostty / foot 的取舍同理，见 AGENTS.md 第 5 节）。
  home.packages = [ kitty ];

  # 整目录软链（不是单文件）：配置里的 `include themes/noctalia.conf` 走相对路径，
  # 要按 ~/.config/kitty/ 解析；而且以后哪天 noctalia 出了 kitty 模板，也要求这个目录可写
  # （指向只读 store 的软链会让模板写入失败，同 niri / foot 的坑）。
  xdg.configFile."kitty".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nix-config/dotfiles/kitty";
}
