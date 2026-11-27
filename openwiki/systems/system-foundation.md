---
type: system
title: 系统基础层：网络、内核、兼容层与设备特权
description: modules/nixos 里与桌面无关的那一半：NetworkManager 加防火墙与那几个显式放行的端口（LocalSend + 本机开发用）、zram 作为唯一 swap 及其 swappiness 取舍、CachyOS 内核的 pstate 与"缓存决定一切"的约束、nix-ld 为什么还要额外塞 icu、字体图标包的点名一致性，以及三种设备特权模型（组 / setcap wrapper / systemd 模块自管）的并列对比。
tags: [system, networkmanager, firewall, zram, kernel, nix-ld, fonts, docker, ollama, vmware, privileges]
verified:
  - by: openwiki/0.9.0
    at: 2026-11-27T03:15:15.509Z
sources:
  - id: openwiki-source-5aa0bdb44bb756ae47154906
    resource: repo://modules/nixos/base.nix
  - id: openwiki-source-2528fbdbac0bc2807915711c
    resource: repo://modules/nixos/bluetooth.nix
  - id: openwiki-source-da1a5268c1f44264b508e08e
    resource: repo://modules/nixos/compat.nix
  - id: openwiki-source-730341b8458676cc35de21a9
    resource: repo://modules/nixos/docker.nix
  - id: openwiki-source-400aec73c0ef031b02a0f6dc
    resource: repo://modules/nixos/fonts.nix
  - id: openwiki-source-b9ad4f64d814b2aca1205aad
    resource: repo://modules/nixos/icons.nix
  - id: openwiki-source-4b04f21450d5d6a346b6324d
    resource: repo://modules/nixos/kernel.nix
  - id: openwiki-source-a08697702befb8e04e741ad5
    resource: repo://modules/nixos/ollama.nix
  - id: openwiki-source-173c9b81bdfb9ab0e8cadcda
    resource: repo://modules/nixos/packet-capture.nix
  - id: openwiki-source-ebc2fab374af80f974fd10d8
    resource: repo://modules/nixos/shell.nix
  - id: openwiki-source-2fabee3f0e5090bb0c0f6747
    resource: repo://modules/nixos/ssh.nix
  - id: openwiki-source-153f854e6e5cc0534ae58838
    resource: repo://modules/nixos/vmware-host.nix
  - id: openwiki-source-9b23504502657d5292374759
    resource: repo://modules/nixos/vmware.nix
generated: { by: "pi", at: "2026-11-27T03:15:15.509Z" }
---

# 系统基础层

这一层是"与桌面无关"的那一半：即使不装 niri，这些模块也该在。按关注点分四组——**网络与内存**、**内核与兼容层**、**字体与图标**、**设备特权**。

## 一、网络与防火墙

`networking.networkmanager.enable = true`：用 NM 而不是 systemd-networkd，因为桌面 shell 要能改网络（noctalia 的 wifi 组件直接操作 NM），而 systemd-networkd 没有这层运行时 API。

防火墙默认**全拦**，只显式放行几个端口（`base.nix` L9-L15）：

- `53317` TCP + UDP：LocalSend（TCP 传文件、UDP 做组播发现）。不放行时对方**找不到本机**、只能发不能收。注释里还留了一条：组播发现仍然有问题时加 `networking.firewall.checkReversePath = "loose"`。
- `8080` / `8081` / `33060`：本机临时开发用的（scet-restore 的 hub UI、agent `/healthz`、以及 socat 转发到容器 MySQL 3306，供外部测试机连 `scet-edge` / `go-view`）。这三个不属于桌面配置，用完应该收回。

值得注意的"**没**放行"清单——每一个都是有意为之：

| 端口 | 服务 | 为什么不开 |
| --- | --- | --- |
| 22 | sshd | 由 `services.openssh.openFirewall = true` 自己开，不在 base.nix 里重复写 |
| 5201 | iperf3 服务端 | 只当客户端用 |
| 11434 | ollama | 只监听 `127.0.0.1`，需要局域网访问时再一起改 host 与 openFirewall |
| 1883/9001/6379 | mosquitto / redis | 容器端口绑 `127.0.0.1` |

`services.openssh` 的取舍：密码登录开、`PermitRootLogin = "no"`、`KbdInteractiveAuthentication = true`。也就是"允许密码登录普通用户，不允许 root 直连"——牺牲一部分安全换可用性，因为这台是个人开发机而不是对外服务器。

系统 shell 层同理：`programs.zsh.enable` 全局开，但只把 `keith` 的 shell 改成 zsh，**root 保持默认**。理由是 root 只在救命时用，用默认 shell 能少一层"zsh 配置坏了导致 root 也进不去"的风险。

## 二、zram：系统里唯一的 swap

```
zramSwap.enable = true;                  # → /etc/systemd/zram-generator.conf
boot.kernel.sysctl."vm.swappiness" = 100;
```

- **`hardware-configuration.nix` 的 `swapDevices = [ ]`、磁盘上没有 swap 分区**，所以 `swapon --show` 只有 `/dev/zram0`、`free` 里那 15Gi 交换全是它。这是设计，不是当年装系统时漏配。
- 生成出来的配置是 `zram-size = 50 / 100 * ram`、`zstd`、`swap-priority = 5`。30Gi 内存 → 约 15.3Gi 虚拟 swap。
- **它不预留内存**（空闲约 20KB 内核内存），真实容量受物理内存限制：zstd 对匿名页一般 2.5~3.5:1，全填满约吃 5Gi。所以它是"吸收内存尖峰、推迟 OOM"的保险，**不是额外内存**。
- **`swappiness = 100`**：zram 场景下压缩一页比丢一页 page cache 划算。默认的 60 是"尽量别用 swap"时代的取值，会让内核倾向丢文件缓存而不去压冷匿名页，等于把 zram 闲置着。
- **代价：不能休眠**。`/sys/power/state` 里有 `disk`，但 cmdline 无 `resume=`、也没有持久化 swap 后端。要休眠得在 btrfs root 上开约 32Gi swapfile（必须 `chattr +C` 关 COW）或加分区——本机双系统（350G NTFS + 600G btrfs）没有空闲空间，而且自动挂起是注释掉的，所以这个代价目前是 0。

排查三件套：

```bash
zramctl                        # 用了多少
cat /proc/swaps
cat /proc/pressure/memory      # 真实内存压力（比 free 有意义）
grep pswp /proc/vmstat         # 真发生过换入换出吗
```

本机典型情况：uptime 一天多、`pswp` 计数为 0——说明它只是在兜底，没真的在用。

## 三、内核：CachyOS LTO + Zen4

`pkgs.cachyosKernels.linuxPackages-cachyos-latest-lto-zen4`（Clang + ThinLTO，按 Zen4 编译；8945H 是 Zen4 / family 25，这一档真吃得到）。

两条容易记反的约束：

- **`overlays.pinned` 只往 `pkgs` 里多塞一个 `cachyosKernels` 属性，不替换本仓库的 nixpkgs**；换成 `overlays.default` 会拿我们的 nixpkgs 编内核，hash 与缓存对不上就得本地跑 Clang+ThinLTO。详见 [包源与缓存](../mechanisms/package-sources-and-caches.md)。
- **`boot.kernelParams = [ "amd_pstate=active" ]` 眼下是 no-op**：6.18 的默认就是它（实测 `/proc/cmdline` 里压根没这个参数，而 `amd_pstate/status` 已是 `active`、`scaling_driver` 是 `amd-pstate-epp`）。留着纯属保险——CachyOS 内核 config 自带 `CONFIG_AMD_PSTATE_DEFAULT_MODE`，换内核时默认值可能变。

**刻意不做的**：`passive` / `guided` / `amd_prefcore=disable` / `amd_dynamic_epp=enable`；SCX / BORE / BMQ / RT 调度器；常驻 performance governor。这台机器是日常 + 开发，要的是吞吐、稳定、空闲省电，EPP 交给 `power-profiles-daemon` 切（见 [桌面会话](desktop-session.md)）。

## 四、兼容层：nix-ld 与它缺的那个库

`programs.nix-ld.enable = true` 让**非 Nix 编译的动态链接二进制**能跑：NixOS 没有 `/usr/lib`，而这类程序（预编译的 .NET 工具、rustup 的官方 toolchain）的 ELF 解释器写死 `/lib64/ld-linux-x86-64.so.2`。nix-ld 提供一个占位解释器并把它的库目录追加进 `LD_LIBRARY_PATH`。

默认库集合是 zlib / openssl / systemd 之类，**没有 icu**。而 mason 装的 `marksman` 是 GitHub Releases 的 .NET 9 自包含单文件，启动时 `dlopen("libicuuc.so.<版本>")` 做全球化支持——找不到就在静态构造里 `FailFast`（退出码 134，报 `Couldn't find a valid ICU package installed on the system`）。

```nix
programs.nix-ld.libraries = [ pkgs.icu ];
```

**不要**改成 `DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1`：那会让所有 .NET 程序失去区域/排序支持，而且只在设了变量的进程里生效（`nix-daemon` 更是完全不继承 shell 变量）。手工验证不用等 rebuild：

```bash
LD_LIBRARY_PATH=$(nix eval --raw nixpkgs#icu)/lib marksman --version
```

这条兼容层还有两个隐性依赖：rustup 的 toolchain（动态链接的官方构建）也走它；链接器 `cc`/`gcc`/`ld` 由 `modules/home/nvim.nix` 装的那份提供。

## 五、字体与图标：点名的 family 必须真的存在

`fonts.nix` 装四个包，每个都有明确职责：`maple-mono.NF-CN`（拉丁 + 终端主字体，自带 Nerd 图标与中文）、`lxgw-wenkai`（中文默认，霞鹜文楷）、`nerd-fonts.jetbrains-mono`、`nerd-fonts.symbols-only`（图标兜底，少了会变豆腐块）。

关键约束：**`fonts.conf` 里点名的 family 必须能在这些包里找到**。解析不到时 serif/sans-serif/monospace 会**整体** fallback 到 DejaVu，整段配置白写（历史事故见 [陷阱索引](../operations/known-pitfalls.md)）。

反过来，`WenQuanYi` / `Microsoft YaHei` / `SimHei` / `SimSun` 这些是**占位名**：`fonts.conf` 用 `mode="assign"` 把它们映射到 LXGW WenKai，所以不需要真装——实测未安装的 family 一样能被 assign 覆盖。也不再需要 source-han-sans/serif，缺字由 Noto CJK 兜底。

`icons.nix` 的四项各有理由：papirus（`startup.kdl` 注释里 gsettings 写的名字）、adwaita（兜标准名与 symbolic 图标，也是别的主题的 `Inherits` 目标）、`bibata-cursors`（**装在 system 级**是为了 greeter 用户也解析得到）、`glib` + `gsettings-desktop-schemas`（只有命令没有 schema 时 `gsettings` 报 `No such schema`）。

## 六、设备特权的三种模型

这台机器上"让普通用户碰到需要特权的设备"有三种做法，选哪种取决于**特权落在进程上还是落在设备上**：

| 模型 | 例子 | 机制 | 代价 |
| --- | --- | --- | --- |
| 组 + setcap wrapper | tcpdump / dumpcap | 二进制挂 `cap_net_raw`，属组开放执行 | 精确到能力，不用 sudo |
| 组 + 守护进程 | docker | 用户进 `docker` 组 = 等价 root | 组权限极宽，只给自己机器用 |
| systemd 模块自管 | ollama | 模块处理 `/dev/kfd`、`/dev/dri`、`render` 补充组 + `DynamicUser` | 不手写 udev，但只能在模块支持的范围内调 |

抓包那组的细节值得记：**GUI 本身不要特权，要特权的是 `dumpcap`**。`programs.wireshark` 默认装的是 `wireshark-cli`（只有 tshark/dumpcap、没有界面），所以显式 `package = pkgs.wireshark`。`usbmon`（抓 USB 的 udev 规则）保持默认关。

docker 侧只做两件事：`virtualisation.docker.enable`（daemon 由 systemd 管）+ host 里的 `docker` 组。**没有**为它写额外的 daemon 配置，也没有把 podman 混进来——podman 在 `modules/home/edge.nix` 里只做 rootless、不碰 docker socket。

## 七、Ollama：为什么不走 docker

`services.ollama` 用 NixOS 原生模块而不是 `deploy/` 下的 compose，理由是**设备权限**：本机 AMD Radeon 780M 核显要 ROCm，模块已经处理好 `/dev/kfd`、`/dev/dri`、`render` 补充组与 `DynamicUser` 沙箱，还直接支持 `rocmOverrideGfx`。在 docker 里这些都要手工映射设备、设 `HSA_OVERRIDE_GFX_VERSION`，更容易漏。

四个参数都不是可选的：

- **`package = pkgs.ollama-rocm`**：26.05 的模块删了 `acceleration` 选项，改用 package 选后端。不能依赖默认的 `pkgs.ollama`——它只在全局开 `nixpkgs.config.rocmSupport` 时才等价 rocm，否则**静默退回 CPU**。
- **`rocmOverrideGfx = "11.0.0"`**：780M 是 gfx1103，不在 ROCm 官方支持列表，不覆盖会报 `no compatible GPUs`；冒充同代独显 gfx1100 是社区验证过的做法。
- **`OLLAMA_IGPU_ENABLE = "1"`**：Ollama 默认会主动丢弃核显（日志 `dropping integrated GPU`），不设它即使被识别成 gfx1100 也会退回 100% CPU。
- **`OLLAMA_KEEP_ALIVE = "30m"`**：补全场景频繁请求，默认 5 分钟卸载后下次输入要重新加载模型。

只监听 `127.0.0.1:11434`（与 mosquitto/redis 一致的取舍）。模型落 `/var/lib/ollama/models`（systemd `StateDirectory` 管理、重启不丢），**刻意不搬到 `~/data/ollama`**：启用 `DynamicUser` 后 bind 路径的属主/权限很容易写不进去。

## 八、VMware：宿主与客户机是两个模块

- `modules/nixos/vmware-host.nix`：`virtualisation.vmware.host.enable`，**被 host import**，在这台机器上跑虚拟机。附带 `boot.kernelParams = [ "transparent_hugepage=never" ]`——`vmware-vmx` 在 THP 开启时会持续唤醒 `kcompactd0`，表现为宿主机空转也有一核偏高。
- `modules/nixos/vmware.nix`：`virtualisation.vmware.guest.enable`，反过来在 VMware 里跑 NixOS，**没有被任何 host import**，是给将来准备的死代码。

`vmware-workstation` 是 unfree 且 `redistributable = false`（2024-11 起个人免费但 nixpkgs 仍标 unfree），所以白名单里有它。

## 九、蓝牙：问题几乎都不在 BlueZ 里

`modules/nixos/bluetooth.nix`。本机是**MT7922 组合卡**：Wi-Fi 走 `mt7921e`（PCIe），蓝牙是同一模块上的 **USB 功能**（`0489:e0f5 "Wireless_Device"`，`btusb` + MediaTek 的 `btmtk` 固件，BlueZ 5.86）。所以「卡顿 / 掉连 / 重连慢」优先怀疑下面四条，而不是先换 BlueZ 参数：

| 层 | 设置 | 不设会怎样 |
| --- | --- | --- |
| USB 运行时 PM（模块级） | `boot.extraModprobeConfig = "options btusb enable_autosuspend=0"` | 默认 `enable_autosuspend=Y`、`power/control=auto`、autosuspend 延迟 2s——空闲两秒功能就被挂起，第一个包要先 resume（延迟尖峰），resume 失败就是 `hci0` 消失 / `command tx timeout`，只能重启 bluetoothd |
| USB 运行时 PM（设备级） | udev 把 `0489:e0f5` 的 `power/control` 钉成 `on` | 模块参数只管 btusb 发起的 PM；两条一起上才是双保险（换网卡后 VID/PID 变了这条会**静默**失效） |
| `main.conf` 的 `Policy` | `ReconnectAttempts = 15` + `ReconnectIntervals = "1,2,4,8,16"` | 默认 7 次、间隔涨到 64 秒；鼠标垫一挡或离开两分钟，回来可能要等一分钟才恢复 |
| `input.conf` 的 `General` | `UserspaceHID = true`、`IdleTimeout = 0` | 键鼠走内核 HIDP 会出现「设备节点还挂着但收不到输入」的僵死；正整数 `IdleTimeout` 会让键鼠空闲被断开再重连（体感就是“用着用着卡一下”） |

另外两条：

- `FastConnectable = true`：内核把 page scan 窗口调密，按一下键/唤醒主机到连上的体感变短；代价是适配器待机功耗略升。
- `systemd.services.bluetooth.serviceConfig.Restart = "on-failure"`：单元是 `Type=dbus`，不给 `Restart` 时崩一次就被 systemd 标成 failed，之后所有蓝牙操作都失败（面板里就是开关直接变灰）。
- **2.4G Wi-Fi 共存**：MT7922 的 Wi-Fi 和蓝牙共用天线，连 2.4G AP（本机 `scet`）时键鼠延迟和丢包会明显变差，能连 5G 就连 5G——这条配置修不了。
- `main.conf` 的**键名写错不会报错**，bluetoothd 直接忽略。加键前对照 BlueZ 源码的 `src/main.conf`（本机 `/etc/bluetooth/main.conf` 只是 nixpkgs 用 `formats.ini` 生成的两行起底）。

耳机是另一条链路（编解码器与 `bluez5.*` 在 **WirePlumber** 配置里，不在本模块）：出问题看 `wpctl status` / `journalctl --user -u wireplumber`。

## 相关内容

- [主机层](../architecture/host-configuration.md) —— 用户组表与这些 wrapper 的配对关系
- [包源与二进制缓存](../mechanisms/package-sources-and-caches.md) —— 内核缓存、unfree/insecure 放行
- [本地服务与 LLM](../integrations/local-services-and-llm.md) —— ollama 的调用侧与 docker 里的 redis/mosquitto
