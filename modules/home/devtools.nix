{ config, pkgs, ... }:

let
  # 换 JDK 版本只改这一行：26.05 里有 jdk8 / jdk11 / jdk17 / jdk21 / jdk25，
  # `pkgs.jdk` 是 jdk21 的别名。JAVA_HOME 和 nvim 的 jdtls runtimes 都跟着它走
  # （后者从 $JAVA_HOME/release 推导，不写死版本，见 dotfiles/nvim/lua/plugins/lang/java.lua）。
  #
  # 变量名刻意不叫 `jdk`：下面 home.packages 是 `with pkgs; [ ... ]`，
  # 而 pkgs 里正好有个 `jdk` 属性，with 会遮蔽外层 let 绑定 ——
  # 那样改成 jdk17 时列表里仍然静默装 jdk21。
  javaJdk = pkgs.jdk21;

  # 跑 jdtls **本体**的 JVM，与上面 javaJdk 分开：jdt-language-server 1.63.0 在
  # nixpkgs 里写死用 jdk25 启动，它的 OSGi bundle（org.eclipse.core.resources /
  # core.filesystem 等）也声明了 osgi.ee=JavaSE-25。用 jdk21 启动会直接死在
  # "Could not resolve module ... osgi.ee=JavaSE version 25"，
  # "Application org.eclipse.jdt.ls.core.id1 could not be found"。
  # 项目编译目标仍然看 $JAVA_HOME（= javaJdk，jdk21），互不影响。
  jdtlsJdk = pkgs.jdk25;

  # jdtls（Eclipse JDT Language Server）走 nixpkgs 而不是 nvim 的 mason.nvim。
  # 决定性的理由**不是速度**，是"这次下载能不能活下来"：
  #   - mason 的 jdtls 从 download.eclipse.org 拉 51MB，本机实测约 17KB/s，要下将近一小时；
  #     而 mason 在 nvim 退出时会 abort 安装 —— mason.log 里 codelldb 那 133 次
  #     "Installation was aborted" 就是这么攒出来的。基本不可能在一次 nvim 会话里下完。
  #   - nix 这边下载归 nix-daemon 管，可以中断续传、跨多次 `nr` 累积，
  #     不依赖某个编辑器进程一直开着。
  # 已核实的事实：cache.nixos.org 上**有**这个产物（narinfo HTTP 200，nar.zst 约 49MB、
  # NarSize 55MB），所以不需要本地构建；它的 References 里那个 openjdk-21.0.12.1
  # 正是上面 javaJdk 已经在用的 store 路径，不会多下一份 JDK。
  # 但别把"有缓存"读成"下得快"：本机当前对外网速整体很差（同一时刻对 cache.nixos.org
  # 的一次 range 取样只有约 1.2KB/s，比 eclipse.org 还慢），第一次 `nr` 可能照样很久 ——
  # 区别在于 nix 慢可以重试续传，mason 慢等于白下。
  # 包名是 jdt-language-server，**不是** jdtls（nixpkgs 里没有 jdtls 这个属性名，
  # `nix eval nixpkgs#jdtls` 会报 "Did you mean one of gitls or natls?"）。
  jdtls = pkgs.jdt-language-server;

  # playwright 的浏览器 bundle。刻意用 selectBrowsers 而不是现成的
  # `playwright-driver.browsers-chromium`：后者把 withChromiumHeadlessShell 定成 false，
  # 而 playwright ≥1.49 的 `chromium.launch()`（默认 headless）找的是
  # chromium_headless_shell_<rev>/chrome-headless-shell，缺了就直接报
  # "Looks like Playwright was just installed or updated … run playwright install"
  # （export_png.py 就是这么调的，无参 launch）。builders.json 里 headless shell 是单独一项，
  # 不是 chromium 目录里的一个文件，所以只能同时要。
  # 仍然跳过 firefox / webkit：export_png.py 只截 chromium，而那两个是另一套运行时。
  # 默认带 ffmpeg（录屏用，几 MB），留着无妨。
  playwrightBrowsers = pkgs.playwright-driver.selectBrowsers {
    withFirefox = false;
    withWebkit = false;
  };
in
{
  home.packages = with pkgs; [
    go
    # Mason 的 Go 二进制可能引用已被 GC 的 Nix 动态链接器；由 Nix 管理闭包。
    gopls
    gofumpt

    # rust 走 rustup（toolchain 落在 ~/.rustup、shim 在 ~/.cargo/bin），**不装** rustc/cargo。
    # 两个原因：
    # 1. 两者不能并存 —— home-manager 的 home.path 是 buildEnv 且没传 ignoreCollisions，
    #    /etc/profiles/per-user/keith/bin 里的 rustc/cargo 会一直排在 ~/.cargo/bin 前面，
    #    rustup 的 shim 永远不生效；
    # 2. rust-analyzer / rustfmt / clippy 也一并不装：它们走 `rustup component add`，
    #    版本与 toolchain 严格对齐（rustaceanvim 和 conform 都按 PATH 找，天然一致）。
    #    改之前这台机器上 rust-analyzer 其实**哪儿都没有**（nix 没装、mason 里也没有），
    #    lang/rust.lua 的 vim.lsp.enable("rust-analyzer") 一直是空转。
    #
    # 代价（接受再改）：版本从此脱离 flake.lock，由 `rustup default` / 项目 rust-toolchain.toml
    # 决定；~/.rustup 不受 nix GC 管（一个带 RA + src 的 toolchain 约 1–1.5 GB），
    # 要多版本得自己 `rustup toolchain uninstall`。首次激活后需要跑一次：
    #   rustup-init -y --no-modify-path && rustup default stable \
    #     && rustup component add rust-analyzer rustfmt clippy
    # `--no-modify-path` 别省：PATH 由下面的 sessionPath 管，让 rustup 改 zshrc 会重复。
    #
    # rustup 下的官方 toolchain 是动态链接的预编译 ELF（解释器 /lib64/ld-linux-x86-64.so.2），
    # 能跑起来靠 modules/nixos/compat.nix 的 programs.nix-ld；链接器 cc/gcc/ld 已由
    # nvim.nix 装的 gcc 提供，不用额外补。
    rustup

    # node 保持 nixpkgs 的 nodejs（24.x）：iot-edge-ui 的 CI pin 的是 node 20.9，
    # 但那个工程是 vite4 + vue3，24 上跑得动。真要严格对齐 CI 就在工程里
    # `fnm use 20` 或写 devShell，别把全局降到 nodejs_20 —— 会牵连别的项目，
    # 而且 20 已经在 EOL 边缘了。
    nodejs
    yarn

    # pnpm：iot-edge-ui 是 pnpm workspace（pnpm-workspace.yaml + pnpm-lock.yaml），
    # 而系统里原本一个 pnpm 都没有 —— `which pnpm` 偶尔命中的那个是 dsh wrapper 内部的
    # pnpm-only，只存在于 dsh 进程的 PATH 上，普通 shell 拿不到。
    # 版本钉 pnpm_10（10.34）而不是 nixpkgs 默认的 pnpm 11：那个工程的锁文件是
    # lockfileVersion 9.0（pnpm 9/10 写的格式），11 会把它升级重写成 10.0 ——
    # 在共享仓库里就是一条无关的 diff。CI 停在 pnpm 8.x，但 8 根本读不了 9.0 的锁文件，
    # 所以 10 是「能读现有锁文件」里最保守的那一档。
    pnpm_10

    # Java 工具链。**只放一个 JDK**：home-manager 的 home.path 是
    # `buildEnv { paths = cfg.packages; }`，没传 ignoreCollisions（默认 false），
    # 同时放 jdk17 + jdk21 会在 bin/java 上撞车、构建直接失败。
    # 真要多个版本并存，走 direnv + 项目内 devShell（cli.nix 已经装了 direnv/nix-direnv），
    # 别往这里堆。jdk25 同理**不**放这里 —— 它已经由 jdtls 的传递依赖带进存储，
    # 这里只通过 JDTLS_JAVA_HOME 引用其 home 路径（见下面 jdtlsJdk）。
    # gradle 顶层默认是 gradle_8（8.14.4）；要 7/9 写 gradle_7 / gradle_9。
    javaJdk
    maven
    gradle

    # jdtls 本体。它会顺带在 PATH 上放一个 bin/jdtls（上游的 python 包装脚本），
    # 但 nvim 那边**不用**这个入口 —— lang/java.lua 自己拼 java 命令行（要塞 -Xmx、
    # lombok agent、debug bundles），只从这里取 plugins/ 和 config_linux/ 的路径。
    # 所以 PATH 上多出 jdtls 不会和 nvim-jdtls 抢着起 client；真要避免重复启动，
    # 靠的是 lsp.lua 里 mason-lspconfig 的 automatic_enable = { exclude = [ "jdtls" ]; }。
    jdtls

    # conform.nvim 格式化 java 用（lang/java.lua 里 formatters_by_ft.java）。
    # mason registry 里 google-java-format 是 pkg:github/...，本机直连 GitHub Releases
    # 超时（实测 25s 收 0 字节），所以改从这里提供。Apache-2.0，不涉及 unfree 白名单。
    google-java-format

    lsof
    lazygit
    lazydocker
    trash-cli

    tree-sitter

    # playwright 的浏览器**不在** python 包里，得单独装、并用下面的
    # PLAYWRIGHT_BROWSERS_PATH 指过去。只装 chromium：export_png.py 只截 chromium，
    # 三件套（chromium + firefox + webkit）整个拖下来 1 GB 起步。
    # 必须用 nixpkgs 这份（browsers-chromium）而不是上游 `playwright install` 下的预编译包：
    # 上游那套在 NixOS 上没有正确的动态链接器/库路径，直接跑必挂；而且它落在
    # ~/.cache/ms-playwright，不受 nix GC 管。
    # 注意 python 模块本身不在这里 —— 它在 modules/home/python.nix 里跟 python3
    # 绑成 `python3.withPackages`，否则裸 python3 import 不到它。
    playwrightBrowsers
  ];

  # 必须写 .home（= $out/lib/openjdk），不能直接写包路径：$out 顶层只有 bin / include
  # 的软链，release 文件在 $out/lib/openjdk/release，而 jdtls 和 gradle 都要读它。
  #
  # 走 home 层而不是 NixOS 的 programs.java：那个模块是 environment.shellInit
  # （source jdk 的 setup-hook），只对登录 shell 生效；home.sessionVariables 和
  # nvim.nix 里的 EDITOR 走同一条路，从 niri / foot 起来的进程也拿得到。
  # 顺带：mvn / gradle 的 wrapper 只是 `--set-default JAVA_HOME`，所以这里显式设的优先 ——
  # 别指望 wrapper 兜底，它们的 fallback 是 jdk_headless，不带我们要的那个版本。
  home.sessionVariables.JAVA_HOME = "${javaJdk.home}";

  # 给 nvim 的 lang/java.lua 用来启动 jdtls / spring-boot LS **本体**。
  # 必须和项目 $JAVA_HOME 分开：项目 devShell（比如 scet-iot 的 flake）会把
  # PATH 和 JAVA_HOME 换成 jdk8，而 jdtls 1.63.0 需要 jdk25（见上面 jdtlsJdk）；
  # 用 jdk8 启动会报 "Unrecognized option: --add-modules=ALL-SYSTEM" 直接退出。
  # 固定指向 jdtlsJdk（jdk25）；项目编译目标仍由 java.configuration.runtimes
  # 跟着 $JAVA_HOME 走，两者互不影响。
  home.sessionVariables.JDTLS_JAVA_HOME = "${jdtlsJdk.home}";

  # 给 nvim 的 lang/java.lua 用来定位 jdtls 本体（它按 $JDTLS_HOME → $MASON/share/jdtls
  # 的顺序探测）。和 JAVA_HOME 同理走 sessionVariables，从 niri / foot 起的 nvim 才拿得到。
  #
  # 指向 $out/share/java/jdtls 而不是 $out：nixpkgs 的 installPhase 把上游 tarball 重排过，
  # plugins/ features/ config_linux/ 都落在 share/java/jdtls/ 底下（bin/jdtls 才在 $out/bin）。
  # 这个目录下**没有 lombok.jar** —— 上游 tarball 不带，nixpkgs 也没加，
  # java.lua 那边对 lombok 有 fs_stat 守卫，缺了就静默不带，不影响启动。
  home.sessionVariables.JDTLS_HOME = "${jdtls}/share/java/jdtls";

  # rustup 把 rustc/cargo/rust-analyzer/rustfmt/clippy 全做成 ~/.cargo/bin 里的 shim，
  # 必须前插到 PATH：home.sessionPath 是 prepend，所以这里排在 /etc/profiles/.../bin 之前。
  # （上面已经删掉 pkgs.rustc/cargo，但还是前插更稳 —— 系统闭包里别的路径也可能带 rustc。）
  home.sessionPath = [ "${config.home.homeDirectory}/.cargo/bin" ];

  # playwright 找浏览器的唯一入口：指到上面那份 store 路径。
  # 不设的话 python driver 会去 ~/.cache/ms-playwright 找，本机没有、而且那边要用
  # `playwright install` 现场下载（GitHub → cdn.playwright.dev，直连不通，且不受 GC 管）。
  # 反过来也**别**对 store 目录跑 `playwright install`：只读，必然报错，浏览器已经装好了。
  # 走 sessionVariables 而不是 nixos 的 environment.variables：和 JAVA_HOME / JDTLS_HOME 一致，
  # 从 niri / foot 拉起的进程（含 nvim 里的 agent）都拿得到。
  home.sessionVariables.PLAYWRIGHT_BROWSERS_PATH = "${playwrightBrowsers}";
}
