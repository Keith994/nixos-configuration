{ lib, ... }:

{
  programs.git = {
    enable = true;

    settings = {
      init.defaultBranch = "main";

      fetch.prune = true;

      core.editor = "nvim";
    };

    ignores = [
      "*.swp"
      "*.swo"
      ".DS_Store"
    ];

    # 姓名/邮箱这种个人信息单独放在本机，
    # 不强制提交进配置仓库。
    includes = [
      {
        path = "~/.config/git/local.conf";
      }
    ];
  };

  # GitHub CLI。配置**不**走 programs.gh.settings：
  # HM 这个版本会无条件生成 `$XDG_CONFIG_HOME/gh/config.yml`（modules/programs/gh.nix:160，
  # settings 为空也写一份 `{ version = "1"; git_protocol = "https"; editor = ""; }`），
  # 且落成指向 nix store 的只读软链 —— `gh config set editor nvim` 直接报
  # `failed to write config to disk: ... read-only file system`。
  # 两个选择里取后者：
  #   ① 把它软链进仓库（ghostty/config 那套）—— 但 config.yml 是**纯运行态**，
  #      aliases 里很容易带上私有仓库/组织名，公开仓库不该跟踪；
  #   ② 直接关掉这个文件的管理（下面 mkForce false），让 gh 自己写 `~/.config/gh/config.yml`，
  #      仓库里一个字不留。默认值不丢：gh 在 `editor` 为空时回退 $EDITOR（nvim.nix 已设），
  #      git_protocol 默认也是 https —— 想要非默认就用 `gh config set`，写完只存在仓库外。
  # hosts.yml（存 token）同样不接管：明文凭据只该由 `gh auth login` 写在仓库外。
  programs.gh = {
    enable = true;

    # 让 https 形式的 git push/pull 直接用 gh 的 token，不再单独配 PAT。
    # 这个版本 HM 里本来就默认 true（gh.nix:122），写出来只是明示。
    # 只影响 https://github.com 的远程；SSH 远程（git@github.com）不经过它。
    # 需要先 `gh auth login`，没登录时 git 会提示认证失败。
    gitCredentialHelper.enable = true;
  };

  # 关掉构建期生成，gh 首次 `config set` / 登录时自己会创建这个文件。
  xdg.configFile."gh/config.yml".enable = lib.mkForce false;
}
