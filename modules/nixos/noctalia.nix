{ ... }:

{
  # noctalia 的 wifi / 蓝牙 / 电源模式 / 电池组件依赖这几个系统服务，缺了对应组件就是灰的。
  # networking.networkmanager 已经在 base.nix 开了；蓝牙在 modules/nixos/bluetooth.nix
  # （那边只管 enable + 调优，面板照旧消费系统 BlueZ）。
  # power-profiles-daemon 与 tuned 二选一，本仓库没用 tuned。
  services.upower.enable = true;
  services.power-profiles-daemon.enable = true;
}
