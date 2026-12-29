{ pkgs, ... }:

let
  version = "0.26.1";
  pi-web = pkgs.writeShellApplication {
    name = "pi-web";
    runtimeInputs = [ pkgs.nodejs ];

    # npm 包内已有 Next.js 产物和 Linux PTY 预编译模块。首次运行交给 npm
    # 填充用户缓存，不做全局安装，也不运行依赖的安装脚本。
    text = ''
      export PI_WEB_SKIP_VERSION_CHECK=1
      exec npm exec --yes --ignore-scripts --package='@agegr/pi-web@${version}' -- pi-web "$@"
    '';
  };
in
{
  home.packages = [ pi-web ];
}
