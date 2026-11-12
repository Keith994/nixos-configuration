{ lib, pkgs, ... }:

let
  # billion-context —— 架在任意编码助手和模型 API 之间的上下文压缩代理，命令是 `bili`。
  # 上游只发 npm 包（预编译的 dist/，没有构建步骤），所以用 buildNpmPackage 把
  # `billion-context` 和它的依赖（zod、mysql2、可选的 jimp）一起钉进 store；
  # 锁文件在 ./billion-context/{package.json,package-lock.json}。
  #
  # 升级 = 改下面的 version + 重生成锁文件 + 重算 npmDepsHash：
  #   cd modules/home/ai/billion-context
  #   npm install --package-lock-only --ignore-scripts
  #   nix run nixpkgs#prefetch-npm-deps -- package-lock.json
  version = "0.1.213";

  billion-context = pkgs.buildNpmPackage {
    pname = "billion-context";
    inherit version;

    src = ./billion-context;

    npmDepsHash = "sha256-+yOG/5RxL0nMiGfLqSUfoUIc3QJsQ72S+SsfnR/oN74=";

    # dist/ 是随包发布的，不跑上游的 build（那需要它的 kernel/ 子模块和 tsup）。
    dontNpmBuild = true;
    npmRebuild = false;

    nativeBuildInputs = [ pkgs.makeWrapper ];

    postInstall = ''
      mkdir -p $out/bin

      # 必须包一层 wrapper：
      # 1. 代理会自更新（每 3 分钟检查 npm，然后 npm install -g 到自己的目录）。
      #    store 是只读的，这一步只会报错，所以用 ACP_AUTO_UPDATE=0 彻底关掉；
      #    升级走这里的 version。
      # 2. `bili plugin install claude/codex/...` 会往客户端配置里写
      #    `node <root>/dist/...` 形式的 hook/MCP 命令，node 必须在 PATH 上。
      #    另外 better-sqlite3 引擎是运行时自己下到 ~/.cache/billion-context 的，
      #    用 Node >= 22 的内置 node:sqlite 也行，不需要额外的 native 依赖。
      makeWrapper ${pkgs.nodejs}/bin/node $out/bin/bili \
        --add-flags "$out/lib/node_modules/billion-context-env/node_modules/billion-context/dist/index.js" \
        --prefix PATH : ${lib.makeBinPath [ pkgs.nodejs ]} \
        --set ACP_AUTO_UPDATE 0

      ln -s bili $out/bin/bili-proxy
    '';

    meta = with lib; {
      description = "Context compression proxy for coding agents (bili)";
      homepage = "https://github.com/ranxianglei/billion-context";
      license = licenses.mit;
      platforms = platforms.unix;
      mainProgram = "bili";
    };
  };
in
{
  home.packages = [ billion-context ];
}