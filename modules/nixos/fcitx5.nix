{ pkgs, ... }:

{
  i18n.inputMethod = {
    enable = true;
    type = "fcitx5";

    fcitx5 = {
      waylandFrontend = true;

      addons = with pkgs; [
        fcitx5-gtk
        kdePackages.fcitx5-qt
        (fcitx5-rime.override {
          rimeDataPkgs = [
            rime-ice
          ];
        })
      ];
    };
  };

  environment.systemPackages = with pkgs; [
    kdePackages.fcitx5-configtool
  ];

  # 客户端自绘候选框（client-side input panel）的主题查找路径。
  #
  # 服务端 classicui 的候选框（GTK immodule：ghostty / foot / 浏览器）由 fcitx5 进程自己画，
  # 它的 XDG_DATA_DIRS 里带 fcitx5-with-addons 的 store 路径，所以能找到 default-dark。
  # 但微信这类程序把 fcitx5-qt 的 platforminputcontext **静态**编进主程序，声明
  # ClientSideInputPanel 能力后候选框由**应用**自己画，fcitx5-qt 的 FcitxTheme 只用
  # XDG_DATA_DIRS 里的 `fcitx5/themes/<Theme>/theme.conf`。而 nixpkgs 的
  # environment.pathsToLink 默认不含 /share/fcitx5，于是
  # /run/current-system/sw/share/fcitx5 根本不存在 → 找不到 theme.conf 时它退化成
  # 写死的白色兜底主题（#ffffff 底、#a5a5a5 高亮），症状就是“只有微信的候选框是白的”。
  # 补这一行让系统 profile 暴露 share/fcitx5，所有客户端自绘的程序都能读到
  # ~/.config/fcitx5/conf/classicui.conf 里那个 Theme（现在是 default-dark）。
  # 排查细节记在 AGENTS.md 第 8 节第 19 条。
  environment.pathsToLink = [ "/share/fcitx5" ];
}
