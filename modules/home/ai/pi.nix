{ pkgsUnstable, ... }:

{
  # pi（@mariozechner/pi-coding-agent）：终端 AI 编码代理。
  # 包取自 pkgsUnstable：26.05 的 nixpkgs 里还停在 0.75.4，unstable 已经是 1.5.2。
  # flake.lock 的 nixpkgs-unstable 暂时钉在 b228aa10（2026-11-10 升 1.5.2 的提交），
  # 因为 nixos-unstable 分支当时还没带上它；等分支前进后 `nu nixpkgs-unstable` 即可回到分支头。
  # 和 wechat 一样属于「单个包吃 unstable」（见 AGENTS.md 第 8 节第 17 条）：
  # 它 MIT、不涉及 unfree 放行；unstable 的产物在 cache.nixos.org 上，不会本地编译。
  # mainProgram = pi，不像 dsh 要走 npx；只要求 Node >= 20.6，没有 dsh 那套原生 addon 的坑。
  #
  # 注意：这里只装 pi 本体。它的扩展 / 技能 / 包一律用 `pi install <source>` 管理，落在仓库外
  # 的 `~/.pi/agent/`（npm 包在 `npm/node_modules`，git 包在 `git/<host>/<repo>`，
  # 列表记在 `~/.pi/agent/settings.json` 的 `packages`），不归这份 flake 管、也不进版本库。
  # 所以换机器要照 settings.json 里的 packages 逐条重跑 `pi install`（git 源需要走 10800 代理）。
  home.packages = [
    pkgsUnstable.pi-coding-agent
  ];
}