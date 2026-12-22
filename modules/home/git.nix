{ lib, pkgs, ... }:

let
  # gh 是 Go 程序（net/http），只读 `HTTPS_PROXY` / `HTTP_PROXY` 环境变量，
  # **不认** git 的 `http.proxy` —— 所以 `git push` 能走代理不代表 `gh api` 也能。
  # 套一层 wrapper：10800 在监听（clash 开着）就注入代理，否则直连，
  # 避免 clash 没起时 gh 因为连不上代理直接失败（本机直连 GitHub 时好时坏，
  # 但 api.github.com 通常还能碰）。
  # 注意这层代理会被 gh 拉起的 git 子进程继承（`gh repo clone` / `gh pr checkout`），
  # 这是想要的：同一条命令里别一半走代理一半直连。
  ghWrapped = pkgs.writeShellApplication {
    name = "gh";
    text = ''
      # 只看端口能不能 accept，不发 HTTP 请求（本机命令感知不到这一下）
      if (exec 3<>/dev/tcp/127.0.0.1/10800) 2>/dev/null; then
        exec 3<&- 3>&-
        export HTTPS_PROXY="http://127.0.0.1:10800"
        export HTTP_PROXY="$HTTPS_PROXY"
        # 本机 / 局域网不要绕代理
        : "''${NO_PROXY:=localhost,127.0.0.1,::1}"
        export NO_PROXY
      fi

      exec ${pkgs.gh}/bin/gh "$@"
    '';
  };
in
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
      # 整个 .docs 是 AI 工作记录的独立本地仓库，不作为 gitlink 加入业务仓库。
      "/.docs/"
      # per-directory python 环境（modules/home/python.nix）：.envrc 要入库，
      # 但 venv 与 direnv 的缓存都是可重建的运行态。
      ".venv/"
      ".direnv/"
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

    # 用上面那层 wrapper 代替 pkgs.gh：它只多一件事 —— 按 10800 是否在监听注入代理，
    # 然后 exec 真正的 gh。git 的 credential helper 也指向这里（见 gh.nix:189），
    # 那个子命令不发网络请求，多一次本机 connect 检查无感。
    package = ghWrapped;

    # 让 https 形式的 git push/pull 直接用 gh 的 token，不再单独配 PAT。
    # 这个版本 HM 里本来就默认 true（gh.nix:122），写出来只是明示。
    # 只影响 https://github.com 的远程；SSH 远程（git@github.com）不经过它。
    # 需要先 `gh auth login`，没登录时 git 会提示认证失败。
    gitCredentialHelper.enable = true;
  };

  # 关掉构建期生成，gh 首次 `config set` / 登录时自己会创建这个文件。
  xdg.configFile."gh/config.yml".enable = lib.mkForce false;
}
