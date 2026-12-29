{ pkgs, ... }:

{
  programs.fzf = {
    enable = true;
    enableZshIntegration = true;
  };

  programs.zoxide = {
    enable = true;
    enableZshIntegration = true;
  };

  programs.eza = {
    enable = true;
    enableZshIntegration = true;
  };

  programs.bat.enable = true;

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };

  home.packages = with pkgs; [
    fastfetch
    ripgrep
    fd
    jq

    tree
    wget
    curl
    unzip

    htop
    btop
    gdu
    tldr
    parted
    exfatprogs
    # 进度查看工具 progress -w
    progress
    icu
    file
    just
    sshpass
    ncdu
    imagemagick
    wtype
    tuios
  ];
}
