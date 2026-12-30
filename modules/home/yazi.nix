{ config, pkgs, ... }:

let
  # 直接打包官方静态 musl 发布版，升版只需更新版本与归档哈希，不编译 Rust。
  yaziPackage = pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
    pname = "yazi";
    version = "26.9.1";
    src = pkgs.fetchurl {
      url = "https://github.com/sxyazi/yazi/releases/download/v${finalAttrs.version}/yazi-x86_64-unknown-linux-musl.zip";
      hash = "sha256-m5w53szPjLD/U6fWN9OPinnZO70AmfTqnGGe9rs5L10=";
    };

    nativeBuildInputs = with pkgs; [
      installShellFiles
      makeWrapper
      unzip
    ];
    dontBuild = true;
    dontStrip = true;

    installPhase = ''
      runHook preInstall
      install -Dm755 yazi "$out/bin/yazi"
      install -Dm755 ya "$out/bin/ya"
      install -Dm644 LICENSE "$out/share/licenses/yazi/LICENSE"
      for program in yazi ya; do
        installShellCompletion --cmd "$program" \
          --bash "completions/$program.bash" \
          --fish "completions/$program.fish" \
          --zsh "completions/_$program"
      done
      runHook postInstall
    '';

    postFixup = ''
      wrapProgram "$out/bin/yazi" --prefix PATH : "${pkgs.lib.makeBinPath runtimeDeps}"
    '';

    meta = {
      homepage = "https://yazi-rs.github.io/";
      license = pkgs.lib.licenses.mit;
      mainProgram = "yazi";
      platforms = [ "x86_64-linux" ];
    };
  });

  # 保留原上游 wrapper 的工具与本机视频缩略图依赖，只注入 Yazi 的 PATH。
  runtimeDeps = with pkgs; [
    file
    jq
    poppler-utils
    _7zz
    ffmpeg
    fd
    ripgrep
    resvg
    fzf
    zoxide
    imagemagick
    chafa
    ffmpegthumbnailer
  ];
in
{
  programs.yazi = {
    enable = true;
    package = yaziPackage;
    enableZshIntegration = true;
  };
  xdg.configFile."yazi".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nix-config/dotfiles/yazi";
}
