{ pkgs, ... }:

let
  herdr-app = pkgs.stdenv.mkDerivation (finalAttrs: {
    pname = "herdr-app";
    version = "0.1.21";

    src = pkgs.fetchurl {
      url = "https://releases.herdr.dev/app/${finalAttrs.version}/herdr-app-linux-x86_64.tar.gz";
      hash = "sha256-vNUFWyMJJozdnn+ktt36Pjq8XG/7Ez3L5hzqRKSlHTU=";
    };

    nativeBuildInputs = [
      pkgs.autoPatchelfHook
      pkgs.copyDesktopItems
      pkgs.makeWrapper
    ];
    buildInputs = [
      pkgs.libxcb
      pkgs.libxkbcommon
      pkgs.stdenv.cc.cc.lib
    ];

    # 图形后端通过 dlopen 加载这些库，ELF 的 NEEDED 不包含它们。
    runtimeDependencies = map pkgs.lib.getLib [
      pkgs.libglvnd
      pkgs.libxkbcommon
      pkgs.vulkan-loader
      pkgs.wayland
    ];

    dontBuild = true;
    installPhase = ''
      runHook preInstall

      install -Dm755 herdr-app "$out/bin/herdr-app"
      install -Dm644 herdr-app.svg "$out/share/icons/hicolor/scalable/apps/herdr-app.svg"
      install -Dm644 -t "$out/share/licenses/herdr-app" LICENSE THIRD-PARTY-NOTICES

      runHook postInstall
    '';

    desktopItems = [
      (pkgs.makeDesktopItem {
        name = "herdr-app";
        desktopName = "Herdr";
        comment = "Terminals and coding agents that keep running";
        exec = "herdr-app";
        icon = "herdr-app";
        startupWMClass = "herdr-app";
        categories = [ "Development" ];
      })
    ];

    # 由 Nix 更新桌面程序；继续使用 PATH 上已有的 herdr-core。
    postFixup = ''
      wrapProgram "$out/bin/herdr-app" --set HERDR_APP_NO_UPDATE 1
    '';

    meta = {
      description = "Herdr desktop app";
      homepage = "https://github.com/herdrdev/herdr-app";
      license = pkgs.lib.licenses.asl20;
      mainProgram = "herdr-app";
      platforms = [ "x86_64-linux" ];
    };
  });
in
{
  home.packages = [ herdr-app ];
}
