{ pkgs, ... }:

let
  # 当前 nixpkgs 没有这个包；官方 Linux 二进制是静态链接的，无需修补 ELF。
  skillshare = pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
    pname = "skillshare";
    version = "0.38.10";

    src = pkgs.fetchurl {
      url = "https://github.com/runkids/skillshare/releases/download/v${finalAttrs.version}/skillshare_${finalAttrs.version}_linux_amd64.tar.gz";
      hash = "sha256-0JCccFHUy8ecSGKnGNCuavzXfxVVRyOxGz5Ma7AoZX8=";
    };
    sourceRoot = ".";

    installPhase = ''
      runHook preInstall
      install -Dm755 skillshare "$out/bin/skillshare"
      install -Dm644 LICENSE "$out/share/licenses/skillshare/LICENSE"
      runHook postInstall
    '';

    meta = {
      description = "Sync skills across AI coding tools";
      homepage = "https://github.com/runkids/skillshare";
      license = pkgs.lib.licenses.mit;
      mainProgram = "skillshare";
      platforms = [ "x86_64-linux" ];
    };
  });
in
{
  # 只提供 CLI 给终端和 Herdr；不自动初始化或同步任何 agent 的配置。
  home.packages = [ skillshare ];
}
