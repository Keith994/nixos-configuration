{ config, ... }:

{
  # claude-code 本体在 apps.nix 的 home.packages 里；这里只负责它的状态栏脚本。
  #
  # 挂到 ~/.claude/ 而不是 xdg.configFile：Claude Code 的状态栏是 settings.json 里
  # `statusLine.command` 指向的一个可执行脚本路径，而 settings.json 本身是仓库外的
  # 手工文件（bili 的 claude lane 会往里面写托管块：env.ANTHROPIC_BASE_URL、
  # SessionStart/SubagentStart hooks），用 HM 接管会跟那套写入打架。
  # 所以这里只软链脚本，settings.json 里那一行仍然是手写。
  #
  # 单文件 out-of-store 软链：改脚本不用 rebuild；可执行位来自仓库里的文件本身
  # （git 记 100755），symlink 执行时按目标文件的权限走。
  home.file.".claude/statusline.sh".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nix-config/dotfiles/claude/statusline.sh";

  # 费用按 DeepSeek 价目实算需要知道“哪几天算中国法定节假日”（节假日按谷时计价）。
  # 清单是数据文件，不是配置：每年 11 月国务院公布次年安排后补日期即可，改完不用 rebuild。
  home.file.".claude/cn-holidays.txt".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nix-config/dotfiles/claude/cn-holidays.txt";
}
