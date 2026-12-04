{ pkgs, ... }:

let
  # direnv 的 `use uv`：进入目录时按 .python-version 准备 .venv 并激活。
  #
  # 为什么用 uv 而不是全局装一堆 python3xx：
  #   - home.path 是 buildEnv、没传 ignoreCollisions，两个 nixpkgs python 会同时
  #     提供 bin/python3 / bin/python3-config，装第二个直接构建失败（和 devtools.nix
  #     里 JDK 那条注释同一个原因）；
  #   - uv 自己管解释器（落在 ~/.local/share/uv/python，不在 store 里），
  #     可以要哪个版本就下哪个版本，互不冲突，也不需要每个项目写一份 shell.nix；
  #   - 项目里只有一个 .venv，依赖不会串到别的工程（系统 python 只当兜底）。
  #
  # 已知代价（见 AGENTS.md 第 8 节第 35 条）：uv 的 CPython 从 GitHub Releases 下，
  # 本机直连 github.com 经常超时，首次 py-pin 一个新版本时得让 uv 有代理。
  uvDirenvLib = pkgs.writeText "uv.sh" ''
    # ~/.config/direnv/lib/uv.sh —— 由 modules/home/python.nix 生成，别手改。
    # 用法：项目根目录 .envrc 写 `use uv`（py-pin 会自动写好并 direnv allow）。

    # 只取 pyvenv.cfg 里记录的版本：uv 写 version_info，CPython 自带 venv 写 version。
    _uv_venv_version() {
      sed -n 's/^version_info *= *//p;s/^version *= *//p' .venv/pyvenv.cfg 2>/dev/null | head -n 1
    }

    use_uv() {
      local wanted="" have=""

      if [[ -f .python-version ]]; then
        # .python-version 允许 "3.12" / "3.12.7" / "cpython-3.12.7-…" 三种写法
        wanted="$(head -n 1 .python-version | tr -d '[:space:]')"
      fi

      watch_file .python-version
      watch_file pyproject.toml
      watch_file uv.lock

      have="$(_uv_venv_version)"

      # 三种情况都重建：venv 不存在、.python-version 指定了别的版本、venv 是坏的。
      # 版本按前缀互相比较，3.12 与 3.12.7 视为同一档；.python-version 写成
      # cpython-3.12.7-linux-x86_64-gnu 这种全名时不做比对（交给 uv 自己解析）。
      if [[ ! -x .venv/bin/python ]] || {
        [[ "$wanted" =~ ^[0-9] ]] &&
          [[ "$have" != "$wanted"* ]] &&
          [[ "$wanted" != "$have"* ]]
      }; then
        if [[ -e .venv ]]; then
          log_status "uv: .venv 的 Python (''${have:-未知}) 与 .python-version (''${wanted:-未知}) 不一致，重建"
          rm -rf .venv
        else
          log_status "uv: 创建 .venv（Python ''${wanted:-默认}）"
        fi
        uv venv --python "''${wanted:-3}" .venv || return 1
      fi

      # shellcheck disable=SC1091
      source .venv/bin/activate

      # nix 的 python 包装器偶尔会带出来，留着会盖掉 venv 自己的 sys.prefix
      unset PYTHONHOME
    }
  '';

  # 按目录钉版本的入口：写 .python-version + .envrc，再 direnv allow。
  # 只做"声明"，.venv 留给 direnv 下次进入目录时按需创建/重建 ——
  # 这样 `py-pin 3.12` 不需要当场联网，也不会把一个空 venv 焊死在当前 shell 里。
  pyPin = pkgs.writeShellApplication {
    name = "py-pin";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.direnv
    ];
    text = ''
      if [ $# -ne 1 ] || [ -z "''${1:-}" ]; then
        echo "用法: py-pin <版本>   例: py-pin 3.12 / py-pin 3.13.7" >&2
        echo "只在当前目录写 .python-version 与 .envrc，.venv 由 direnv 按需创建。" >&2
        exit 2
      fi

      printf '%s\n' "$1" > .python-version

      if [ ! -f .envrc ]; then
        printf 'use uv\n' > .envrc
      elif ! grep -qx 'use uv' .envrc; then
        printf 'use uv\n' >> .envrc
      fi

      direnv allow .
      echo "已把当前目录钉到 Python $1；进入该目录时 direnv 会创建/重建 .venv 并激活。"
      echo "换版本 = 再跑一次 py-pin <版本>；清理 = rm -rf .venv（下次进入会自动重建）。"
    '';
  };
in
{
  home.packages = with pkgs; [
    uv

    # 全局只放一个兜底解释器（26.05 的 python3 = 3.13.x）：给 `#!/usr/bin/env python3`
    # 这类脚本、以及没进 venv 的一次性脚本用。**不要**在这里 pip install ——
    # store 是只读的，要装包就进项目（uv add）或 `uv tool install`。
    # 多版本共存别往这里加，见文件头的注释。
    #
    # 带上了 playwright：它是 **import 型**模块（`from playwright.sync_api import …`），
    # 单把 `python3Packages.playwright` 放进 home.packages 只会多一个 bin/playwright CLI，
    # 裸 python3 依旧 `ModuleNotFoundError` —— 它是另一个 deriviation，不在解释器的
    # site-packages 里。withPackages 把两者编到同一个 env，import 和 CLI 都有了。
    # 浏览器另装（`playwright-driver.browsers-chromium`，见 devtools.nix），
    # 靠 `PLAYWRIGHT_BROWSERS_PATH` 指过去；**别**对它跑 `playwright install`。
    (python3.withPackages (ps: [ ps.playwright ]))

    pyPin
  ];

  xdg.configFile."direnv/lib/uv.sh".source = uvDirenvLib;
}
