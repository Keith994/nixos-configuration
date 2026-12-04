{ config, lib, pkgs, ... }:

let
  # nixpkgs 26.11 起，内核模块改用 kmodigest 做确定性签名（见 pkgs/os-specific/linux/kernel/common-flags.nix），
  # 并在 aggregateModules 里把每个模块的 <mod>.ko.cer 汇总成 modules.cer，再由 rebuild-image.nix
  # 用 scripts/insert-sys-cert 嵌进内核镜像。
  #
  # 问题：vmware-host-modules 的 Makefile 是自己 install 到 $out/lib/modules/*/misc 的，不走
  # `make modules_install`，而签名恰好只发生在 modinst 阶段 —— 所以 .ko 没签名、也没有 .ko.cer，
  # 内核模块树聚合时直接失败：
  #   cat: misc/vmmon.ko.cer: No such file or directory
  # 这里在 install 之后自己补一遍 kmodigest（就地签名 .ko 并写出同名 .cer）。
  vmwareModules =
    config.boot.kernelPackages.vmware.overrideAttrs (old: {
      nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ pkgs.kmodigest ];

      # 签名是追加在 .ko 文件末尾的，而 fixup 阶段的 `strip -S -p` 会把它当作
      # 节外数据削掉（实测 628033 → 626920 字节），证书就和模块对不上了。
      # 模块本身的 debug 信息上游 install 时已经 strip 过，这里直接不 strip 代价极小。
      dontStrip = true;

      postInstall = (old.postInstall or "") + ''
        for ko in $out/lib/modules/*/misc/*.ko; do
          chmod u+w "$ko"
          kmodigest "$ko"
        done
      '';
    });
in
{
  # VMware Workstation 宿主：在这台机器上跑虚拟机。
  # 和 modules/nixos/vmware.nix 不是一回事 —— 那个是 guest（反过来在 VMware 里跑 NixOS），
  # 当前没有被任何 host import。
  virtualisation.vmware.host.enable = true;

  # nixpkgs 的 vmware-host 模块会塞进一份未签名的 kernelPackages.vmware，
  # 列表选项会合并，所以这里 mkForce 掉换成签名过的版本。
  boot.extraModulePackages = lib.mkForce [ vmwareModules ];

  # vmware-vmx 在透明大页开启时会持续唤醒 kcompactd0（模块文档明确点出的问题），
  # 表现为宿主机空转时也有一核偏高，所以把 THP 关掉。
  boot.kernelParams = [ "transparent_hugepage=never" ];
}
