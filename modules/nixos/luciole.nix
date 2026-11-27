{
  inputs,
  pkgs,
  ...
}:

{
  imports = [ inputs.luciole.nixosModules.default ];

  # 装在**系统层**而不是 home-manager，理由是它的 FileChooser portal 后端：
  # NixOS 的 xdg.portal 模块把 NIX_XDG_DESKTOP_PORTAL_DIR 钉成
  # /run/current-system/sw/share/xdg-desktop-portal/portals，xdg-desktop-portal 只从这个目录
  # 加载 *.portal（补丁里是「设了就 goto out，其它配置目录全忽略」）。装在用户 profile 里的
  # luciole.portal 因此对 portal 前端不可见，FileChooser=luciole 会被当成没装而跳过、静默落回 gtk。
  # 系统层安装靠 xdg.portal 模块的 pathsToLink，把 /share/xdg-desktop-portal 链进那个目录。
  # 当然，回收站/网络位置需要的 services.gvfs 在 niri.nix。
  programs.luciole.enable = true;

  # 上游 0.1.0（revCount 476 / 8341cea）的 meson.build 开了 warning_level=3 + werror=true，
  # 而 src/fs/archive_type.cpp:71 的 `for (const auto [suffix, compression] : …)` 在 GCC 下会触发
  # -Werror=range-loop-construct（structured binding 拷贝了 pair），本地编译直接失败；
  # 上游 main（88bf6de）仍未修。这里只给那一行补引用、保留 werror ——
  # 用 --replace-fail 是为了上游哪天改写了这一行时构建直接报错，提醒我们把这段删掉。
  programs.luciole.package =
    inputs.luciole.packages.${pkgs.stdenv.hostPlatform.system}.default.overrideAttrs
      (old: {
        postPatch = (old.postPatch or "") + ''
          substituteInPlace src/fs/archive_type.cpp \
            --replace-fail 'for (const auto [suffix, compression] :' \
              'for (const auto& [suffix, compression] :'
        '';
      });

  # 想钉偏好（~/.config/luciole/config.toml，构建期跑 `luciole config validate`）再加
  # inputs.luciole.homeModules.default：注意它会把同一个包也塞进 home.packages（无害，
  # 同一 store 路径），设了 settings 才有实际作用。
}
