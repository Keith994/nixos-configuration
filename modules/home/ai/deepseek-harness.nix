{ pkgs, config, ... }:

let
  # 真正启动 dsh 的内部脚本。
  # 这个脚本是在 `npx --package=...` 创建好的环境里运行，
  # 此时 command -v dsh 会找到 npm 包里的 dsh。
  # 这里的 node 是外层 `fnm exec` 放进 PATH 的官方 node（见下面 wrapper 的 text）。
  dshRunner = pkgs.writeShellScript "dsh-runner" ''
    entry="$(readlink -f "$(command -v dsh)")"

    exec node \
      --expose-internals \
      "$entry" \
      "$@"
  '';

  # `dsh plugin` 会把参数转发给 profile 目录里的 pnpm，pnpm 必须在 dsh 进程的
  # PATH 上。但 pkgs.pnpm 自己带一份 node，直接加进 runtimeInputs 会按 PATH 顺序
  # 遮蔽 fnm 给出的官方 node（dsh 的宿主层只认官方构建的 node），所以只暴露它的 bin。
  pnpmOnly = pkgs.symlinkJoin {
    name = "pnpm-only";
    paths = [ pkgs.pnpm ];
    postBuild = ''
      rm -f $out/bin/node $out/bin/npx $out/bin/corepack
    '';
  };

  dshFor = version: pkgs.writeShellApplication {
    name = "dsh";

    # 这里**刻意不放任何 node**：dsh 的宿主层只认官方构建的 node，nixpkgs 自己编的
    # node 会让它在宿主准备阶段硬失败（原因与实测见仓库 AGENTS.md 第 7 节），所以 node
    # 一律用 fnm 取（`fnm exec --using=...`，默认 26，可用 DSH_NODE_VERSION 覆盖）。
    # gcc / python3 / gnumake 是给 node-gyp 用的：像 dsh-better-sidebar 依赖的
    # node-pty 这类包要在安装时现场编译原生模块。它们只在 wrapper 的 PATH 上，
    # 不进全局环境（devtools.nix 里那个 nixpkgs 的 nodejs 24 与 dsh 无关）。
    runtimeInputs = with pkgs; [
      fnm
      coreutils
      pnpmOnly
      gcc
      python3
      gnumake
    ];

    text = ''
      # dsh 0.2.x 的宿主层（dsh-app-boot 的 installRuntimeInterception）用原生
      # node-addon-require-builtin 反汇编运行中 node 的机器码来定位 V8 getter，
      # 因此只认官方发布的 node 二进制；nixpkgs 自己编的 node 会以
      #   node-addon-require-builtin unsupported: Unsupported/no-getter
      #   (x64 sysv getter is not a recognized this->field accessor)
      # 硬失败（nodejs-slim-24.19.0 与 nodejs-26.8.2 都实测过）。所以 node 一律由
      # fnm 提供，不再看调用者 PATH 上是什么，见仓库 AGENTS.md 第 7 节。
      dsh_node="''${DSH_NODE_VERSION:-26}"

      if ! node_version_out="$(fnm exec --using="$dsh_node" -- node --version 2>&1)"; then
        echo "dsh: 无法通过 fnm 取得 Node $dsh_node，而 dsh 只认官方构建的 node。" >&2
        echo "     $node_version_out" >&2
        echo "     装一个官方版本：fnm install $dsh_node" >&2
        echo "     （也可用 DSH_NODE_VERSION 指定别的版本；详见仓库 AGENTS.md 第 7 节）" >&2
        exit 1
      fi

      # 官方 v26 是验证过的版本；别的官方版本未必不行，所以只提醒不拦。
      case "$node_version_out" in
        v2[6-9]* | v[3-9][0-9]*) ;;
        *) echo "dsh: 警告：fnm 给出的 node 是 $node_version_out，dsh 只在官方 Node 26 上验证过。" >&2 ;;
      esac

      # npx 与 runner 里的 node 都在这一个 fnm 上下文里解析，保证是同一个官方 node。
      exec fnm exec --using="$dsh_node" -- npx \
        --yes \
        --package=@deepseek-ai/dsh@${version} \
        -- ${dshRunner} "$@"
    '';
  };

  dsh = dshFor "0.4.0-rc.1";

  dshTuiVersion = "0.21.3";
  dshTuiLauncher = pkgs.runCommand "dsh-tui-launcher-${dshTuiVersion}" {
    src = pkgs.fetchurl {
      url = "https://registry.npmjs.org/@deepseek-harness-tui/dsh-tui/-/dsh-tui-${dshTuiVersion}.tgz";
      hash = "sha512-iiShqosCRBHTeS9IZo5loJC0fYUxS9sGeV6FCeVDKir1/HfNO5ASEmjVhy6vIx8avV9kMIaq9GJjTkWwBw2++g==";
    };
  } ''
    mkdir -p "$out"
    tar -xzf "$src" -C "$out" --strip-components=1 package/package.json package/bin/dsh-tui.js
  '';

  dshTui = pkgs.writeShellApplication {
    name = "dsh-tui";
    # TUI 0.21.3 的 peer 支持到 0.3.0-rc.2；保留独立内核和数据目录，不随 CLI / Web 升级。
    runtimeInputs = [ (dshFor "0.3.0-rc.2") pkgs.fnm pnpmOnly ];
    text = ''
      export DSH_HOME="${config.xdg.dataHome}/deepseek-harness-tui"
      export DSH_TUI_UPDATE_LAUNCHER=0
      # 走 dsh CLI，让已有的 wrapper 用官方 Node 和 --expose-internals 启动宿主。
      export DSH_TUI_HOST_ENTRY=0
      exec fnm exec --using="''${DSH_NODE_VERSION:-26}" -- \
        node ${dshTuiLauncher}/bin/dsh-tui.js "$@"
    '';
  };

  # `dsh web` 由 systemd user 服务按需运行。启动时最多等 60s 让 mixed-port
  # 10800 进入监听，再决定是否注入代理环境；等不到就直连启动。
  # --no-open：服务不直接打开浏览器，用 dsh-web-url 从 journal 取带 token 的启动 URL。
  dshWeb = pkgs.writeShellApplication {
    name = "dsh-web";
    runtimeInputs = [ pkgs.coreutils pkgs.netcat ];
    text = ''
      proxy="http://127.0.0.1:10800"
      no_proxy="localhost,127.0.0.1,::1,192.168.0.0/16,10.0.0.0/8,172.16.0.0/12"

      for ((i = 0; i < 60; i++)); do
        if nc -z 127.0.0.1 10800 2>/dev/null; then
          export http_proxy="$proxy" https_proxy="$proxy" all_proxy="$proxy"
          export HTTP_PROXY="$proxy" HTTPS_PROXY="$proxy" ALL_PROXY="$proxy"
          export NO_PROXY="$no_proxy" no_proxy="$no_proxy"
          break
        fi
        sleep 1
      done

      exec ${dsh}/bin/dsh web --no-open --port 3080
    '';
  };

  # 每次重启 `dsh web` 都会换一个 launch token，所以从 journal 里取最新一条启动
  # URL。默认交给 xdg-open，`--print` 只打印（方便复制到别的设备/浏览器）。
  dshWebUrl = pkgs.writeShellApplication {
    name = "dsh-web-url";
    runtimeInputs = with pkgs; [
      systemd
      gnugrep
      gnused
      xdg-utils
    ];
    text = ''
      url="$(journalctl --user -u dsh-web.service -o cat --no-pager 2>/dev/null \
        | grep -o 'dsh web: http[^ ]*' \
        | tail -n 1 \
        | sed 's/^dsh web: //')"

      if [ -z "$url" ]; then
        echo "dsh-web-url: journal 里没有 dsh-web.service 的启动 URL（服务还没跑过？）" >&2
        echo "  查看状态：systemctl --user status dsh-web.service" >&2
        exit 1
      fi

      if [ "''${1:-}" = "--print" ]; then
        printf '%s\n' "$url"
      else
        exec xdg-open "$url"
      fi
    '';
  };
in
{
  home.packages = [
    dsh
    dshTui
    dshWebUrl
  ];

  home.sessionVariables = {
    DSH_HOME = "${config.xdg.dataHome}/deepseek-harness";
  };

  # DSH 会依次加载 $DSH_HOME/AGENTS.md 和 ~/.agents/AGENTS.md。这里只放 DSH 专用补充，
  # 不复制通用策略，也不在 Nix 求值时读取用户的私有文件。
  xdg.dataFile."deepseek-harness/AGENTS.md".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nix-config/dotfiles/dsh/agent-rules.md";

  # 执行宿主也可能读取 ~/.dsh；旧入口指向当前 DSH_HOME，让按正文去重生效。
  home.file.".dsh/AGENTS.md".source =
    config.lib.file.mkOutOfStoreSymlink "${config.xdg.dataHome}/deepseek-harness/AGENTS.md";

  # Web UI 默认不自启，只在需要时手动启动；仍随图形会话停止。
  # 端口被手动实例占用时 systemd 会按默认 StartLimit 重试几次后放弃，不会无限刷。
  systemd.user.services.dsh-web = {
    Unit = {
      Description = "DeepSeek Harness Web UI";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = "${dshWeb}/bin/dsh-web";
      Environment = [
        "DSH_HOME=${config.xdg.dataHome}/deepseek-harness"
      ];
      Restart = "on-failure";
      RestartSec = "5s";
    };
  };
}
