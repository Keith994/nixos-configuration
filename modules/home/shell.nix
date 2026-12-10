{
  pkgs,
  config,
  ...
}:

let
  # 外部代理（GUI.for.SingBox 等）的 mixed-port：HTTP 与 SOCKS5 共用同一个端口，
  # 所以 http:// / socks5:// 两种写法都通。全仓库统一成 http://，
  # 免得同一个端口出现两种 scheme（端口值同时被 modules/home/noctalia.nix 引用，改要一起改）。
  proxy = "http://127.0.0.1:10800";

  # 给命令做前缀用的代理环境。只作用于被启动的客户端进程：真正下载 store 路径的是
  # nix-daemon，它不继承这些变量 —— 受益的是 flake 输入抓取（github / api.github.com）这类
  # 客户端侧请求，所以 `sudo env` 这种写法够用。
  proxyEnv = "http_proxy=${proxy} https_proxy=${proxy} all_proxy=${proxy}";

  # 本机与内网不走代理，取值与 modules/home/noctalia.nix 的 noctalia-proxy 保持一致，
  # 否则访问 localhost / 局域网服务也会被塞进代理。
  noProxy = "localhost,127.0.0.1,::1,192.168.0.0/16,10.0.0.0/8,172.16.0.0/12";
in
{
  home.file.".local/bin/nix-update".source = ../../scripts/nix-update.sh;

  # npm 全局包（目前只有 pi-memory 的搜索后端 qmd）走用户级 prefix，不写进 nix store：
  # 本机 `npm prefix -g` 指向 nodejs-slim 的 store 路径，是只读的，`npm i -g` 会直接失败。
  # prefix 在 ~/.npmrc 里设成 ~/.local/share/npm-global，这里只负责把它挂上 PATH ——
  # 与 devtools.nix 的 ~/.cargo/bin 同一套思路（HM 的 sessionPath 是前插）。
  # ~/.dbx/bin 同理：dbx（数据库客户端）的 MCP server 是它自己的安装脚本解出来的
  # 二进制（不在 nix store 里），且 ~/.zshrc 归 HM 管、脚本追加 PATH 会失败。
  home.sessionPath = [
    "$HOME/.local/share/npm-global/bin"
    "$HOME/.dbx/bin"
    # uv 的 tool 安装目录（`uv tool install ruff` 等）与 cny.nix 的 cny-rate 都落在这里。
    # 之前这条路径没进 PATH，cny-rate 只能被状态栏按绝对路径调用。
    "$HOME/.local/bin"
  ];

  programs.zsh = {
    enable = true;
    defaultKeymap = "emacs";

    setOptions = [ "AUTO_CD" ];

    enableCompletion = true;

    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;

    # ── 自愈：__HM_SESS_VARS_SOURCED 被长驻进程继承后，sessionPath 整段失效 ──
    # HM 生成的 hm-session-vars.sh 开头有「已 source 过就直接 return」的守卫，
    # 而它会 export 这个变量。一旦某个 shell 把它带进了长驻进程（niri、终端模拟器、
    # pi 本身），之后所有子 shell 都在守卫处 return 0：PATH 里的
    # ~/.local/share/npm-global/bin、~/.cargo/bin，以及 JAVA_HOME / EDITOR /
    # JDTLS_HOME 等 sessionVariables 全部丢失。表现是「nr 也跑了、新终端还是找不到 qmd」。
    # 判据不用 PATH 而用 EDITOR：它是 HM 必设的 soft 变量，为空说明整段没跑。
    # 写进 envExtra（落到 ~/.zshenv）而不是 initContent，是为了非交互 shell 也能自愈。
    envExtra = ''
      if [ -n "''${__HM_SESS_VARS_SOURCED-}" ] && [ -z "''${EDITOR-}" ]; then
        unset __HM_SESS_VARS_SOURCED
        . "${config.home.profileDirectory}/etc/profile.d/hm-session-vars.sh"
      fi
    '';

    history = {
      size = 10000;
      save = 10000;

      ignoreDups = true;
      ignoreAllDups = true;
      share = true;

      extended = true;
    };

    plugins = [
      {
        name = "fzf-tab";
        src = "${pkgs.zsh-fzf-tab}/share/fzf-tab";
        file = "fzf-tab.plugin.zsh";
      }
    ];

    initContent = ''
      # ── fzf-tab 补全 ──────────────────────────────────────────────
      # zsh 默认只做「大小写敏感的前缀匹配」：候选在进 fzf 面板之前就被筛掉了
      # （打 `readme` 匹配不到 `README`、打 `format` 匹配不到 `clang-format`），
      # 光调 fzf 没用。matcher-list 是「一个接一个试、第一个出候选的生效」，
      # 所以越宽松的规格放越后面，免得打一个字母候选就被冲爆：
      #   ① 大小写不敏感的前缀匹配
      #   ② ＋分段匹配（`f.b` → `foo.bar`、`nv/pl` → `nvim/plugins`）
      #   ③ ＋任意位置匹配（只记得中间几个字：`rge` → `merge`）
      zstyle ':completion:*' matcher-list \
        'm:{a-zA-Z}={A-Za-z}' \
        'm:{a-zA-Z}={A-Za-z} r:|[-_./]=* r:|=*' \
        'm:{a-zA-Z}={A-Za-z} l:|=* r:|=*'

      # 上面只管「zsh 给不给候选」；面板内的过滤是另一套，fzf 默认 smart-case
      # （查询里出现大写就变敏感），跟上面那层不一致，这里强制全不敏感。
      zstyle ':fzf-tab:*' fzf-flags --ignore-case

      # 搜索框的预填内容是 prefix→input→first：当前词为空时（空命令行、`git `
      # 这种参数位）前两个都空，于是拿「第一个候选」当查询词，面板一开就被一个
      # 莫名其妙的查询过滤掉，看着像没触发。只留 input（空词就是空查询、列全部）。
      zstyle ':fzf-tab:*' query-string input

      # 不使用补全菜单（fzf-tab 要自己接管候选，官方 README 的要求）
      zstyle ':completion:*' menu no

      # Tab / Shift-Tab 在候选项之间移动
      zstyle ':fzf-tab:*' fzf-bindings \
        'tab:down' \
        'shift-tab:up'

      # cd 时显示目录预览
      zstyle ':fzf-tab:complete:cd:*' \
        fzf-preview 'eza -1 --color=always $realpath'

      # modules/home/cli.nix 的 programs.fzf.enableZshIntegration 会生成
      # `source <(fzf --zsh)`，它排在 fzf-tab 之后并把 ^I 重绑成 fzf-completion
      # （顺带引入 `**` 触发器）。fzf-tab 官方要求 ^I 的最后绑定者是它自己，
      # 所以在 initContent 末尾抢回来。代价：`ls **<Tab>` 那个自带补全失效。
      bindkey '^I' fzf-tab-complete

      # ── pi 的代理 ────────────────────────────────────────────────
      # 模型请求那层不用管：billion-context 扩展在 pi 进程内起代理，读自己的文件
      # 配置（~/.config/billion-context/billion-context.json 的 upstreamProxy）。
      # 这里补的是 pi 自己的 HTTP：`pi install/update`、web 工具、pi-subs-usage，
      # 以及它 bash 工具里起的 git/npm/uv。pi 用 undici 的 EnvHttpProxyAgent，
      # 只认环境变量；而 NO_PROXY 为空时它是「全部走代理」（连 127.0.0.1 上的
      # bili 端口都会被塞进 clash），所以两个必须一起给。
      # 探测用 zsh/net/tcp（zsh 不支持 bash 那个 /dev/tcp），10800 没起就直连，
      # 免得代理没开时 pi install 直接连接失败。
      pi() {
        if zmodload zsh/net/tcp 2>/dev/null && ztcp 127.0.0.1 10800 2>/dev/null; then
          ztcp -c $REPLY
          env http_proxy=${proxy} https_proxy=${proxy} all_proxy=${proxy} \
            HTTP_PROXY=${proxy} HTTPS_PROXY=${proxy} ALL_PROXY=${proxy} \
            NO_PROXY=${noProxy} no_proxy=${noProxy} \
            pi "$@"
        else
          command pi "$@"
        fi
      }

      # OpenCode 的共享后台服务只在启动时继承环境；已运行的服务不受此包装影响。
      # 代理可用时让客户端及其新启动的服务带上与 pi 相同的代理环境。
      opencode() {
        if zmodload zsh/net/tcp 2>/dev/null && ztcp 127.0.0.1 10800 2>/dev/null; then
          ztcp -c $REPLY
          env http_proxy=${proxy} https_proxy=${proxy} all_proxy=${proxy} \
            HTTP_PROXY=${proxy} HTTPS_PROXY=${proxy} ALL_PROXY=${proxy} \
            NO_PROXY=${noProxy} no_proxy=${noProxy} \
            opencode "$@"
        else
          command opencode "$@"
        fi
      }

      # ── dsh 的代理 ───────────────────────────────────────────────
      # dsh 只在**启动时**读一次 http_proxy / https_proxy / all_proxy（连同大写），
      # 之后模型请求、web_search / web_fetch、MCP HTTP，以及它自己 bash 工具里起的
      # git / npm 都继承这份环境；它不读系统代理。所以和 pi 一样按 10800 是否在监听
      # 决定包不包，代理没开时直接连（DeepSeek 官方 API 直连可用）。
      # 常驻的 `dsh web` 走的是 systemd user 服务（modules/home/ai/deepseek-harness.nix），
      # 由那边自己的 wrapper 做同样的探测，不受这个函数影响。
      dsh() {
        if zmodload zsh/net/tcp 2>/dev/null && ztcp 127.0.0.1 10800 2>/dev/null; then
          ztcp -c $REPLY
          env http_proxy=${proxy} https_proxy=${proxy} all_proxy=${proxy} \
            HTTP_PROXY=${proxy} HTTPS_PROXY=${proxy} ALL_PROXY=${proxy} \
            NO_PROXY=${noProxy} no_proxy=${noProxy} \
            dsh "$@"
        else
          command dsh "$@"
        fi
      }

      source ~/.ai-api.zsh
    '';

    shellAliases = {
      # 基础
      ll = "ls -lah";
      la = "ls -A";
      l = "ls -CF";
      lg = "lazygit";
      td = "tldr";

      # Git
      gs = "git status";
      ga = "git add";
      gc = "git commit";
      gp = "git push";
      gl = "git pull";
      gd = "git diff";

      # NixOS
      # nr / nb / nu / nup 走代理：它们会抓 flake 输入。nc 故意不加 —— 输入都在 store 里时它不需要
      # 网络，留一条代理没起时也能用的路（代理端口没人监听时，带代理的命令会直接连接失败）。
      # 会求值配置的都带 --impure：hosts/nixos-adol/default.nix 要读仓库外的
      # ~/.config/nixos/extra-hosts（纯求值禁止读绝对路径）。nu 只锁输入、不求值，不用加。
      nr = "sudo env ${proxyEnv} NO_PROXY=${noProxy} nixos-rebuild switch --flake ~/nix-config#nixos-adol --impure";
      nb = "sudo env ${proxyEnv} NO_PROXY=${noProxy} nixos-rebuild build --flake ~/nix-config#nixos-adol --impure";
      # nc = "nix flake check ~/nix-config --impure";

      # 全量更新 flake.lock。和 nr/nb 不同，它**不用 sudo**：只写 flake.lock、抓输入，不碰 store。
      # 不带参数时更新全部输入 —— 这正是 AGENTS.md 第 17 节说的会让 nixpkgs-unstable pin 移动的
      # 那个动作，此前没有别名对应它（nup 那个脚本只动 nixpkgs）。--flake 指定仓库，所以任何目录
      # 都能跑；位置参数仍是 input 名，`nu nix-cachyos-kernel` 可以只动内核 pin（内核产物的缓存
      # 走备用镜像，见 modules/nixos/base.nix —— 直连可达，daemon 自己会下，没有手工步骤）。
      nu = "env ${proxyEnv} NO_PROXY=${noProxy} nix flake update --flake ~/nix-config";

      # nix-update 是 scripts/nix-update.sh 那个脚本：里面 `nix flake lock` 一行会继承这里的
      # 变量，而脚本内部的 `sudo nixos-rebuild` 拿不到（sudo 清环境）。
      nup = "env ${proxyEnv} NO_PROXY=${noProxy} nix-update";

      # vpn / unvpn：只改当前 shell 的环境（不写进会话级环境变量）。
      # 大写那组是给只认大写变量名的程序；NO_PROXY 同上，别让本机和内网走代理。
      vpn = "export http_proxy=${proxy} https_proxy=${proxy} all_proxy=${proxy}; export HTTP_PROXY=${proxy} HTTPS_PROXY=${proxy} ALL_PROXY=${proxy}; export NO_PROXY=${noProxy} no_proxy=${noProxy}";
      unvpn = "unset http_proxy https_proxy all_proxy HTTP_PROXY HTTPS_PROXY ALL_PROXY NO_PROXY no_proxy";

      # 编辑配置
      nixcfg = "cd ~/nix-config";
    };
  };
}
