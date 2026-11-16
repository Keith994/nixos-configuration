{ pkgs, ... }:

let
  # VS Code 1.146.0：锁定的 nixpkgs 26.05 里只有 1.144.0，**unstable 也是 1.144.0**
  # （2026-11 实测 `nix eval nixpkgs-unstable#vscode.version`），所以 wechat / gui-for-singbox
  # 那套「单个包吃 unstable」的姿势在这里无效，只能自己把版本顶上去。
  #
  # 做法是**复用 nixpkgs 的 derivation，只换 version / src / rev**：autoPatchelf、
  # wrapper（NIXOS_OZONE_WL → --ozone-platform-hint=auto 那套）、desktop 项、
  # git 扩展签名校验全部照旧，不用抄一遍 vscode.nix，也不会随 nixpkgs 升级漂移。
  #
  # 代价：这个 drv 不可能在 cache.nixos.org 上命中（hash 是我们自己的），首次 switch 会
  # 本地「解包 + patchelf + wrap」，几分钟，纯 I/O，不编译。
  version = "1.146.0";

  # rev 取自 update server 的下载路径段（`.../stable/<rev>/code-stable-x64-<ts>.tar.gz`），
  # 就是 1.144.0 在 nixpkgs 里写的那一个 `rev` 字段，只用于 vscodeServer / Remote SSH。
  rev = "69047191fc427f2f92828279aae1d90d8eeda7ab";

  vscode = pkgs.vscode.overrideAttrs (old: {
    inherit version rev;
    # 别漏了它：generic.nix 里有 `lib.versionAtLeast vscodeVersion "1.94.0"` 这类分支，
    # 不跟着改会按旧版本判断走错补丁路径。
    vscodeVersion = version;

    src = pkgs.fetchurl {
      name = "VSCode_${version}_linux-x64.tar.gz";
      # update.code.visualstudio.com 会 302 到 prss 的 blob 存储，fetchurl 跟得到。
      url = "https://update.code.visualstudio.com/${version}/linux-x64/stable";
      # 升版本就重跑一次：
      #   nix store prefetch-file --json https://update.code.visualstudio.com/<ver>/linux-x64/stable
      # 拿输出的 hash（这个 tarball 约 130 MB，直连可达，不用挂代理）。
      hash = "sha256-y9t73j01jHKXzx2datwW37HQF5UB+ywVLfSFk+OeNgA=";
    };

    # vscodeServer 是 1.144.0 那个 server tarball（另一个 40 MB 下载），只喂给
    # nixosTests.vscode-remote-ssh。我们从不跑那个测试，与其留一份版本错配的假数据，
    # 不如显式置空 —— 需要 Remote SSH 时再按上面同样办法补 hash。
    vscodeServer = null;

    # 1.146 把自带的 ripgrep 从 `node_modules/@vscode/ripgrep/bin/rg` 挪到了
    # `node_modules.asar.unpacked/@vscode/ripgrep-universal/bin/linux-x64/rg`，
    # 而 nixpkgs（1.144 时代）的 postPatch 仍然无条件对**旧路径** `rm` + `ln -s`，
    # 旧路径不存在就整条构建死在 patchPhase：
    #   rm: cannot remove 'resources/app/node_modules/@vscode/ripgrep/bin/rg': No such file or directory
    # 这里补两件事：① 先在旧路径放个占位文件，让那条 rm/ln 过关（nixpkgs 的 rg 会落到
    # 1.146 不再读取的路径上，无害）；② 把真正在用的新路径也换成 nixpkgs 的 ripgrep，
    # 免得用上游捆绑的旧版。nixpkgs 哪天自己适配了这个布局，这段就可以删。
    prePatch = ''
      mkdir -p resources/app/node_modules/@vscode/ripgrep/bin
      : > resources/app/node_modules/@vscode/ripgrep/bin/rg

      rgNew=resources/app/node_modules.asar.unpacked/@vscode/ripgrep-universal/bin/linux-x64/rg
      rm -f "$rgNew"
      ln -s ${pkgs.ripgrep}/bin/rg "$rgNew"
    '';
  });
in
{
  # unfree：`vscode` 是微软闭源构建（不像 vscodium 是 MIT），
  # 放行在 modules/nixos/base.nix 的 allowUnfreePredicate 里，删这个包时记得一起删。
  home.packages = [ vscode ];
}
