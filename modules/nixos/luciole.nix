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

  # 曾经在这里 overrideAttrs 给 src/fs/archive_type.cpp 的 structured binding 补 `&`，
  # 绕开 meson.build 的 warning_level=3 + werror=true 下的 -Werror=range-loop-construct。
  # 2026-12 起上游已把那一行改成 `for (const auto& [suffix, compression] : …)`，
  # 于是 --replace-fail 反过来让构建失败（pattern doesn't match），override 已整个删掉。
  # 若以后又出现同类 GCC 警告导致的构建失败，再按当时那行源码重新加一层最小 override。

  # 想钉偏好（~/.config/luciole/config.toml，构建期跑 `luciole config validate`）再加
  # inputs.luciole.homeModules.default：注意它会把同一个包也塞进 home.packages（无害，
  # 同一 store 路径），设了 settings 才有实际作用。
}
