{
  config,
  ...
}:

{
  # 人民币换算：claude 状态栏（bash）和 pi 的 cny-cost 扩展（node）都调 ~/.local/bin/cny-rate，
  # 所以落点是 ~/.local/bin 而不是各自的应用目录 —— 汇率缓存只有一份，两边口径才不会漂。
  #
  # 脚本本身在 dotfiles/cny/rate.sh：单文件 out-of-store 软链，改完即生效不用 rebuild。
  # 运行态缓存写在 ~/.cache/cny/（仓库外），不参与 Nix 管理。
  home.file.".local/bin/cny-rate".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nix-config/dotfiles/cny/rate.sh";

  # pi 扩展：~/.pi/agent/extensions/*.ts 是 pi 的全局自动发现目录（docs/extensions.md）。
  # 只链这一个文件，不动目录里 pi 自己写的东西（settings.json、npm 装的插件）。
  home.file.".pi/agent/extensions/cny-cost.ts".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nix-config/dotfiles/pi/extensions/cny-cost.ts";
}
