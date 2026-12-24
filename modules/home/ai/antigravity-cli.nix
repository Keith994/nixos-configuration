{ pkgs, ... }:

# Google Antigravity CLI（命令名 `agy`）：Antigravity IDE 那个 agent 的命令行版本，
# 也就是 https://antigravity.google/cli/install.sh 装的东西（脚本落 $HOME/.local/bin/agy）。
#
# 和 IDE 是两条独立的产品线、版本号也不同（IDE 2.x / CLI 1.x），nixpkgs 里都没有。
# 别直接跑官方 install.sh：它本身**只是下载器**（把 tar 里的单文件二进制复制到 ~/.local/bin，
# 然后跑 `agy install` 往 ~/.zshrc / ~/.profile / ~/.bashrc / ~/.zprofile 里写 PATH/alias），
# 而这几个文件在本仓库里是 HM 管的 store 软链，写入必炸（而且 $out 也只读）。
# PATH 已经由 home.packages 提供，`agy install` 那一步完全不需要。
#
# 升级 = 改 version / build / hash：
#   curl -s https://antigravity-cli-auto-updater-974169037036.us-central1.run.app/manifests/linux_amd64.json
#   → `version` / `url` 里的 `<version>-<build>` / `sha512`（hex，转 SRI：nix hash convert --hash-algo sha512 --to sri <hex>）
# 注意 manifest 按平台分（linux_amd64、linux_amd64_musl、linux_arm64 …），本机要的是 linux_amd64。
let
  version = "1.5.22";
  build = "5241614164164608";

  antigravity-cli = pkgs.stdenvNoCC.mkDerivation {
    pname = "antigravity-cli";
    inherit version;

    src = pkgs.fetchurl {
      url = "https://storage.googleapis.com/antigravity-public/antigravity-cli/${version}-${build}/linux-x64/cli_linux_x64.tar.gz";
      hash = "sha512-7q7oAVcgc6j6jBufqqxi/S1+m3boub0n1fFHB8+lxk7oZh4I5X67qKJe/gcUxf6dApop4EEsNS62cUyWmdH7NQ==";
    };

    # tar 里只有一个文件、名字叫 `antigravity`（不是 agy）；上游是 Go + cgo 的动态 ELF
    # （NEEDED 只有 glibc 那组），所以补一次 interpreter 就够，不需要 buildFHSEnv。
    nativeBuildInputs = [ pkgs.autoPatchelfHook ];
    buildInputs = [ pkgs.stdenv.cc.cc.lib ];

    dontUnpack = true;
    installPhase = ''
      runHook preInstall
      tar -xzf $src antigravity
      install -Dm755 antigravity $out/bin/agy
      runHook postInstall
    '';

    # Go 二进制的 pclntab 就是它的「符号表」，strip 掉之后崩溃栈和 --version 里的 build info 会失真，
    # 体积也省不了多少。
    dontStrip = true;

    meta = {
      mainProgram = "agy";
      description = "Antigravity CLI (Google's agent-first coding agent, `agy`)";
      homepage = "https://antigravity.google/cli";
      license = pkgs.lib.licenses.unfree;
      sourceProvenance = [ pkgs.lib.sourceTypes.binaryNativeCode ];
      platforms = [ "x86_64-linux" ];
    };
  };
in
{
  home.packages = [
    # 上游在普通运行时会在后台自更新（"Spawned background update process"），
    # 那在 store 里必然失败，所以用 wrapper 关掉，升级走上面的手工流程。
    (pkgs.symlinkJoin {
      name = "antigravity-cli-${version}";
      paths = [ antigravity-cli ];
      nativeBuildInputs = [ pkgs.makeWrapper ];
      postBuild = ''
        # Linux 上切换账号时，agy 会从 PATH 查找 secret-tool 来访问系统密钥环。
        wrapProgram $out/bin/agy \
          --set AGY_CLI_DISABLE_AUTO_UPDATE 1 \
          --prefix PATH : ${pkgs.lib.makeBinPath [ pkgs.libsecret ]}
      '';
    })
  ];
}
