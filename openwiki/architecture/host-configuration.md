---
type: architecture
title: 主机层：nixos-adol 的引导、网络与用户
description: hosts/nixos-adol 到底承担什么——imports 清单即启用开关、systemd-boot 的代际保留、用户组与特权 wrapper 的配对、extraHosts 读仓库外文件带来的 --impure 契约、locale 与 stateVersion，以及硬件描述文件该不该动。
tags: [host, boot, users, groups, locale, impure, hardware]
verified:
  - by: openwiki/0.9.0
    at: 2026-12-03T06:36:15.278Z
sources:
  - id: openwiki-source-89533bc9f8c3a11a60c6d844
    resource: repo://hosts/nixos-adol/default.nix
  - id: openwiki-source-80ce3e55927d36d6b4157505
    resource: repo://hosts/nixos-adol/hardware-configuration.nix
  - id: openwiki-source-e115da416fe2166567e67e95
    resource: repo://modules/nixos/noctalia.nix
  - id: openwiki-source-173c9b81bdfb9ab0e8cadcda
    resource: repo://modules/nixos/packet-capture.nix
generated: { by: "pi", at: "2026-12-03T06:36:15.278Z" }
---

# 主机层：`hosts/nixos-adol`

这一层只放**这台机器特有**的东西。通用的能力都在 `modules/` 里，host 文件负责三件事：**装配**（哪些模块被启用）、**这台机器的身份**（hostName、UEFI、用户组），以及**唯一一处让求值不纯的地方**（`extraHosts`）。

## `imports` 清单就是启用开关

```nix
imports = [
  ./hardware-configuration.nix
  ../../modules/nixos/base.nix
  ../../modules/nixos/kernel.nix
  ../../modules/nixos/ssh.nix
  ../../modules/nixos/shell.nix
  ../../modules/nixos/fonts.nix
  ../../modules/nixos/icons.nix
  ../../modules/nixos/compat.nix
  ../../modules/nixos/bluetooth.nix
  ../../modules/nixos/kdeconnect.nix
  ../../modules/nixos/niri.nix
  ../../modules/nixos/umbriel.nix
  ../../modules/nixos/luciole.nix
  ../../modules/nixos/noctalia.nix
  ../../modules/nixos/greetd.nix
  ../../modules/nixos/fcitx5.nix
  ../../modules/nixos/ollama.nix
  ../../modules/nixos/docker.nix
  ../../modules/nixos/tailscale.nix
  # ../../modules/nixos/smartdns.nix
  ../../modules/nixos/todesk.nix
  ../../modules/nixos/packet-capture.nix
  ../../modules/nixos/vmware-host.nix
];
```

清单本身在 `hosts/nixos-adol/default.nix#L4-L35`（22 条：`hardware-configuration.nix` + 21 个系统模块），文件里的顺序就是执行/阅读顺序，但**顺序对求值结果无影响**——模块间靠选项声明合并，不靠 import 先后。

Nix **不会自动发现** `modules/nixos/*.nix`——写文件不等于启用。这条清单的副作用是"注释掉一行 = 关掉一整块能力"，比 `enable = false` 更彻底（模块里的 `imports` 也不会被求值）。

现成的例子：`modules/nixos/vmware.nix`（guest 方向的 VMware 支持）存在但**没被任何 host import**，所以它是纯粹的死代码——保留是为了将来在虚拟机里跑这台机器时直接加一行。同理，`modules/nixos/vmware-host.nix` 只被这一台 import 一次，装的是**宿主**侧（VMware Workstation）。反方向的例子是 `modules/nixos/smartdns.nix`：文件还在、模块也还能用，但 import 那一行**当前是注释掉的**（DNS 那层暂时不接），要恢复就把注释去掉再 rebuild。

`modules/nixos/bluetooth.nix` 是最近才从 `noctalia.nix` 里**拆出来**的：原本只有一行 `hardware.bluetooth.enable`，现在装载了 BlueZ 的调优（关 `btusb` 的 USB 自动挂起、重连间隔封顶、`input.conf` 的键鼠 HID 参数）与 udev 规则。放在 `noctalia.nix` 里不对——它跟桌面 shell 无关，没有 noctalia 也该生效（详见 [系统基础层](../systems/system-foundation.md) 的蓝牙一节）。

## 引导器

```nix
boot.loader.systemd-boot.enable = true;
boot.loader.systemd-boot.configurationLimit = 10;
boot.loader.efi.canTouchEfiVariables = true;
```

- `canTouchEfiVariables` 是 UEFI 机器才需要的：让 systemd-boot 把启动项写进 EFI 变量，否则每次内核更新后还得手动从固件菜单里选。
- `configurationLimit = 10` 是**回滚窗口的上限**：超出 10 代就把最旧的代际和它的 boot entry 删掉。这个值是"磁盘/`/boot` 分区容量 vs 出事时想退回的距离"之间的折中，改大之前先确认 `/boot`（vfat，独立分区）放得下。
- 内核本身来自 `modules/nixos/kernel.nix`（CachyOS），不是 nixpkgs 默认内核——见 [系统基础层](../systems/system-foundation.md)。

## 身份与实参

`networking.hostName = "adol"`，而配置名是 `nixos-adol`、目录也是 `hosts/nixos-adol`。**两个名字不一样是刻意的**：主机名短（`adol` 会出现在提示符、mDNS、ssh 里），配置名带前缀（在 `nixos-rebuild --flake .#nixos-adol` 里一眼看出是 NixOS 配置）。改任务栏/提示符里显示的名字要改 `hostName`，改 `nixos-rebuild` 的目标要改 `outputs` 的 key。

## `extraHosts`：全仓库唯一的不纯求值点

```nix
networking.extraHosts = builtins.readFile /home/keith/.config/nixos/extra-hosts;
```

这条一行决定了一整类命令的用法：

- **必须是绝对路径**：flake 纯求值禁止读仓库外的路径（`builtins.readFile` 在 flake 输入里被限制），所以只有 `--impure` 才让它通过。
- **文件缺失 = eval 直接失败**，不是"空 hosts"。新机器上要先 `touch ~/.config/nixos/extra-hosts`。
- **内容在仓库外**是因为仓库公开：里面是 DBeaver 遥测屏蔽（域名黑洞）与内网服务域名映射，两类都不该进公开仓库。
- 连带后果：`nixos-rebuild`、`nix eval`、`nix flake check` **全都要带 `--impure`**。别名里已经加好了（`nr`/`nb`/`nc`/`nup`），手动敲命令时最容易忘——忘了会得到一句看起来像"配置写错了"的报错，实际只是缺 `--impure`。

`builtins.readFile` 是在**求值期**读的，所以改这个文件不需要 rebuild 之外的任何动作，但也不会被 `nix flake check` 单独检测到。

## 用户组与特权 wrapper 的配对

```nix
users.users.keith = {
  isNormalUser = true;
  extraGroups = [
    "wheel"
    "networkmanager"
    "docker"
    "pcap"
    "wireshark"
  ];
};
```

这里的组不是"顺手加的"，每一个都对应一处特权设计：

| 组 | 配对的模块 | 不进组的后果 |
| --- | --- | --- |
| `wheel` | `modules/nixos/ssh.nix`（root 登录关、密码登录开）+ sudo | 不能 `nixos-rebuild switch` |
| `networkmanager` | `modules/nixos/base.nix` 的 `networking.networkmanager.enable` | 不能改网络 |
| `docker` | `modules/nixos/docker.nix` | 只能用 `sudo docker` |
| `pcap` | `modules/nixos/packet-capture.nix` 的 tcpdump wrapper（`cap_net_raw`） | `tcpdump` 打不开网卡 |
| `wireshark` | 同上，wireshark 的 `dumpcap`（`cap_net_raw,cap_net_admin`） | GUI 能开但抓不到包 |

`packet-capture.nix` 的关键细节：**GUI 本身不要特权，要特权的是 `dumpcap`**。模块默认装的是 `wireshark-cli`（只有 `tshark`/`dumpcap`、没有界面），所以显式写了 `package = pkgs.wireshark`。`usbmon`（抓 USB 流量的 udev 规则）保持默认关，本机用不到。

**没有 `dialout`** 是个有意的现状而不是遗漏：udev 把 `ttyUSB*`/`ttyACM*` 归给 `dialout`，而 `keith` 不在里面，所以 `picocom` 现在要 `sudo`。加这一组是系统层决定，注释写在 `modules/home/iot.nix` 那侧（见 [命令行工具分组](../apps/cli-tool-groups.md)）。

## locale：默认英文，但把中文生成出来

```nix
i18n.defaultLocale = "en_US.UTF-8";
i18n.extraLocales = [ "zh_CN.UTF-8/UTF-8" ];
```

两行解决的是两个不同的问题：

- **`extraLocales`**：`dotfiles/niri/environment.kdl` 把会话的 `LANG` 设成了 `zh_CN.UTF-8`，而 NixOS 默认只生成 `en_US.UTF-8` / `C.UTF-8`。那个 locale 不存在时，foot 会明确警告 `invalid locale, falling back to 'C.UTF-8'`，其它程序则是**静默**退回 `C`（排序、日期格式、字体 fallback 全变）。
- **`defaultLocale` 保持英文**：`/etc/locale.conf` 影响的是 systemd/D-Bus 拉起的进程（不是 niri 自己 spawn 的子进程）。这些进程如果是中文 locale，会连带影响 `lang=zh` 相关的行为——字体匹配就是其中之一（见 [陷阱索引](../operations/known-pitfalls.md)）。

## 硬件描述文件：只看不改

`hardware-configuration.nix` 是 `nixos-generate-config` 生成的，文件头就写着"不要改"。它提供的事实值得记住：

- `/` 是 **btrfs**（按 UUID 挂载），`/boot` 是独立 vfat 分区（`fmask=0022`/`dmask=0022`，所以 EFI 文件对所有人可读）。
- **`swapDevices = [ ]`**：磁盘上没有任何 swap。系统里唯一的交换是 zram（`modules/nixos/base.nix`），所以 `free` 里看到 15Gi 交换属预期现象。这也是**不能休眠**的根因。
- `boot.kernelModules = [ "kvm-amd" ]`：KVM 虚拟化在用。
- `boot.initrd.availableKernelModules` 里有 `thunderbolt`、`usbhid`、`nvme`、`sd_mod`——initrd 阶段要能认出这些设备（外接硬盘、USB 键盘都在这条链上）。
- `hardware.cpu.amd.updateMicrocode` 跟 `hardware.enableRedistributableFirmware` 走。
- 末尾 import 了 `installer/scan/not-detected.nix`（`nixos-generate-config` 的标准补丁集）。

真要加 swap 分区或换文件系统，正确做法是重新跑 `nixos-generate-config` 生成一份新的，而不是手改这些行。

## stateVersion

`system.stateVersion = "26.05"`。这个值**不跟 nixpkgs 版本走**：它是"这台机器从哪个版本全新安装"的记录，改了会触发一堆不该触发的状态迁移（数据库 schema、默认值切换、废弃告警）。升级 nixpkgs 时它应该是整个仓库里最不需要动的一行。

## 相关内容

- [flake 装配](flake-composition.md) —— 这份 host 配置怎么被 `nixosSystem` 装配进去
- [系统基础层](../systems/system-foundation.md) —— `base.nix`、`packet-capture.nix`、`kernel.nix` 的机制细节
- [构建、更新与回滚](../operations/build-update-and-rollback.md) —— `--impure` 与代际回滚的日常操作
