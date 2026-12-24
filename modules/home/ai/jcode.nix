{ pkgs, ... }:

let
  version = "1.11.7";
  jcode = pkgs.stdenvNoCC.mkDerivation {
    pname = "jcode";
    inherit version;

    src = pkgs.fetchurl {
      url = "https://github.com/1jehuang/jcode/releases/download/v${version}/jcode-linux-x86_64.tar.gz";
      hash = "sha256-uBiN639lsSl1cL//IT6OiRU4iV7PdxkBjomBATLHNy8=";
    };

    nativeBuildInputs = [
      pkgs.autoPatchelfHook
      pkgs.makeWrapper
    ];

    # 上游 tar 包没有顶层目录；直接安装只依赖 glibc 的 ELF，由 hook 修正解释器。
    dontUnpack = true;
    dontStrip = true;
    installPhase = ''
      runHook preInstall
      tar -xzf "$src" jcode-linux-x86_64.bin
      install -Dm755 jcode-linux-x86_64.bin "$out/bin/jcode"
      runHook postInstall
    '';

    # Nix 管理安装版本，关闭运行时的自动更新。
    postFixup = ''
      wrapProgram "$out/bin/jcode" --set JCODE_NO_AUTO_UPDATE 1
    '';

    meta = {
      description = "Rust coding agent harness";
      homepage = "https://jcode.sh";
      license = pkgs.lib.licenses.mit;
      sourceProvenance = [ pkgs.lib.sourceTypes.binaryNativeCode ];
      platforms = [ "x86_64-linux" ];
      mainProgram = "jcode";
    };
  };
in
{
  home.packages = [ jcode ];
}
