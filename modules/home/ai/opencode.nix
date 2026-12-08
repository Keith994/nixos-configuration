{ inputs, pkgs, ... }:

let
  upstream = inputs.opencode.packages.${pkgs.stdenv.hostPlatform.system}.opencode;
  # v2.4.5 的上游 node_modules 哈希与本机实际构建结果不一致；升级时重新核对。
  nodeModules = upstream.node_modules.override {
    hash = "sha256-mdDpx06d+ua9sjCe5WP1Y+e2CiO0ucWsORkNVeZ/+3g=";
  };
  opencode = upstream.override { node_modules = nodeModules; };
  desktop = (inputs.opencode.packages.${pkgs.stdenv.hostPlatform.system}.opencode-desktop.override {
    inherit opencode;
  }).overrideAttrs
    (old: {
      # 上游 Nix 构建把 CLI 放在 OPENCODE_CLI_DIST，但 build.ts 没有读取它。
      postPatch = (old.postPatch or "") + ''
        substituteInPlace packages/desktop/script/build.ts \
          --replace-fail 'const cli = path.resolve(dir, "../cli/dist")' \
                         'const cli = process.env.OPENCODE_CLI_DIST ?? path.resolve(dir, "../cli/dist")'
        # 本次上游 CLI 构建使用 prod 通道；Desktop 默认却查 service.json，
        # 导致它无法发现 CLI 写入的 service-prod.json，始终停在启动界面。
        substituteInPlace packages/desktop/src/main/service/background-service.ts \
          --replace-fail ': undefined
}

const adopt' ': path.join(process.env.XDG_STATE_HOME || path.join(app.getPath("home"), ".local", "state"), "opencode", "service-prod.json")
}

const adopt'
        substituteInPlace packages/desktop/src/main/service/sidecar-probe.ts \
          --replace-fail 'Service.discover({ version })' \
                         'Service.discover({ version, file: path.join(process.env.XDG_STATE_HOME || path.join(app.getPath("home"), ".local", "state"), "opencode", "service-prod.json") })'
      '';
    });
in
{
  # opencode（anomalyco/opencode）：终端与桌面 AI 编码代理。
  #
  # 包取上游官方 flake 的 `packages.<system>.opencode`（输入在 flake.nix 里，用 tag v2.4.5）。
  # 这套写法与 ghostty.nix / yazi.nix / tmux.nix(herdr) 完全一致：`inputs` 由 flake.nix 的
  # home-manager.extraSpecialArgs 传进来，这里直接取上游 flake 的 outputs。
  # 沿用上游包，仅覆盖 node_modules 的固定输出哈希；该哈希来自本次构建的 got 值，
  # 不能单凭它证明依赖内容可信。其余构建依赖仍使用上游 flake 自己的 nixpkgs。
  home.packages = [
    opencode
    desktop
  ];
}
