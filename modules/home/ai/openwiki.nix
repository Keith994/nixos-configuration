{ lib, pkgs, ... }:

let
  # openwiki —— 给代码仓 / 本机知识库生成「带证据」的 Markdown wiki 的 CLI。
  # 上游只发预编译 dist/（npm 包，无构建步骤），所以和 billion-context 一样用
  # buildNpmPackage 把 `openwiki` 和它的依赖一起钉进 store；锁文件在 ./openwiki/。
  #
  # 升级 = 改下面的 version + 重生成锁文件 + 重算 npmDepsHash：
  #   cd modules/home/ai/openwiki
  #   npm install --package-lock-only --ignore-scripts
  #   nix run nixpkgs#prefetch-npm-deps -- package-lock.json
  version = "0.9.0";

  openwiki = pkgs.buildNpmPackage {
    pname = "openwiki";
    inherit version;

    src = ./openwiki;

    npmDepsHash = "sha256-kXjyi2+O7j3gDJAl4i+WGdwRBA2fXBPiiMzkDLZzD9g=";

    # dist/ 随包发布，没有 build 脚本；但有一个**必须编译**的原生依赖：
    # better-sqlite3（@langchain/langgraph-checkpoint-sqlite 用它存会话 checkpoint）。
    # 默认它会走 prebuild-install 去 GitHub 下预编译二进制，沙箱里没有网必失败，
    # 所以要显式强制源码编译 —— node headers 由 npm 的 config hook 通过
    # npm_config_nodedir 提供，stdenv 提供编译器。
    dontNpmBuild = true;
    env.NPM_CONFIG_BUILD_FROM_SOURCE = "true";

    nativeBuildInputs = [ pkgs.makeWrapper ];

    postInstall = ''
      mkdir -p $out/bin

      # 用 node 显式跑 dist 入口，而不是依赖 npm 生成的 bin 软链：
      # 上游 bin 的 shebang 是 `#!/usr/bin/env node`，store 里的 PATH 不一定带 node。
      # 另外 openwiki 把运行态（~/.openwiki/.env、onboarding、claims）写在 HOME 下，
      # 不需要额外变量；TUI 需要真终端，非 TTY 时上游会自动降级成 --print 模式。
      # 默认模型与路由（对全部仓库生效，可用同名环境变量覆盖）：
      # - 模型钉在 1017 快照，别用无日期别名（OpenRouter 上是另一个商品页，默认
      #   endpoint 贵 ~2.7 倍）。
      # - OPENWIKI_OPENROUTER_PROVIDER_ONLY 是上游自带的 provider allowlist，
      #   只留便宜且在 1017 上实测可跑工具调用的几家，避免被路由到高价 endpoint。
      # 注意：上游没有 strict tool schemas 开关；openwiki 的工具 schema 本身
      # 带可选参数且不是 additionalProperties:false，强行 strict 会被 provider 拒。
      makeWrapper ${pkgs.nodejs}/bin/node $out/bin/openwiki \
        --add-flags "$out/lib/node_modules/openwiki-env/node_modules/openwiki/dist/cli/cli.js" \
        --prefix PATH : ${lib.makeBinPath [ pkgs.nodejs ]} \
        --set-default OPENWIKI_MODEL_ID "deepseek/deepseek-v4.1-flash-1017" \
        --set-default OPENWIKI_OPENROUTER_PROVIDER_ONLY "sail-research,ambient,cohere,deepinfra,wafer"
    '';

    meta = with lib; {
      description = "Agent-maintained Markdown wiki with source evidence (OpenWiki)";
      homepage = "https://github.com/langchain-ai/openwiki";
      license = licenses.mit;
      platforms = platforms.unix;
      mainProgram = "openwiki";
    };
  };
in
{
  home.packages = [ openwiki ];
}
