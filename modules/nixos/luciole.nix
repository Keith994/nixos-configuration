{ inputs, ... }:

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

  # 想钉偏好（~/.config/luciole/config.toml，构建期跑 `luciole config validate`）再加
  # inputs.luciole.homeModules.default：注意它会把同一个包也塞进 home.packages（无害，
  # 同一 store 路径），设了 settings 才有实际作用。
}
