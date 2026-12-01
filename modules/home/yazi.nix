{ config, pkgs, inputs, ... }:

{
  programs.yazi = {
    enable = true;
    # 上游 wrapper 接受 runtimeDeps，而 HM 的 extraPackages 会传入不兼容的参数。
    package = inputs.yazi.packages.${pkgs.stdenv.hostPlatform.system}.default.override {
      runtimeDeps = defaults: defaults ++ [ pkgs.ffmpegthumbnailer ];
    };
    enableZshIntegration = true;
  };
  xdg.configFile."yazi".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nix-config/dotfiles/yazi";
}
