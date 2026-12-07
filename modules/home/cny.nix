{
  config,
  ...
}:

{
  # 人民币换算：claude 状态栏调 ~/.local/bin/cny-rate 拿汇率，
  # 脚本在 dotfiles/cny/rate.sh，单文件 out-of-store 软链，改完即生效不用 rebuild。
  # 运行态缓存写在 ~/.cache/cny/（仓库外），不参与 Nix 管理。
  #
  # pi 那边的 cny-cost 扩展已移除：footer 不再额外挂一段 ¥（pi 自己的 $ 行仍是内置的）。
  home.file.".local/bin/cny-rate".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nix-config/dotfiles/cny/rate.sh";
}
