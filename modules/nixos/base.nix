{ lib, pkgs, ... }:

{
  networking.networkmanager.enable = true;

  # LocalSend 是局域网直连：TCP 53317 传文件、UDP 53317 做组播发现。
  # 防火墙默认全拦，不放行这两个端口时对方找不到本机、只能发不能收。
  # 组播发现还有问题的话再加 networking.firewall.checkReversePath = "loose";
  networking.firewall.allowedTCPPorts = [
    53317
    8080 # scet-restore hub（UI + agent 接口）
    18080 # 与 8080 一样放行入站 TCP
    8081 # scet-restore agent /healthz
    33060 # socat 转发到本机 MySQL 3306，供外部测试机连 scet-edge/go-view
  ];
  networking.firewall.allowedUDPPorts = [ 53317 ];

  time.timeZone = "Asia/Shanghai";

  # 启动菜单限制 10 项不删除旧世代；按时间回收以释放未引用的 store 路径。
  # 这不是保留固定数量：30 天内构建频繁时仍可能超过 10 个。
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 15d";
  };

  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];

    # noctalia 官方 Cachix（包里没有 nix cache 的构建）：不加这两行，inputs.noctalia 的包就得本地编译。
    # 注意：一旦给不支持的 substituter 签名，nix 会直接接受它下的包，所以 key 要照官方文档抄。
    #
    # CachyOS 内核（modules/nixos/kernel.nix）的缓存。上游 flake 自己在 nixConfig 里带了它的
    # 官方缓存，但 nixConfig **只在直接操作那个 flake 时生效**，作为本仓库的 input 时不会自动
    # 带上 —— 所以必须在这儿自己配一份。少了它，Clang+ThinLTO 的内核要在笔记本上本地编，很久。
    #
    # CachyOS 内核使用上游当前文档列出的官方缓存 cache.lantian.pub/lantian；备用镜像
    # cache.xinux.uz 已不可用。
    # 注意 daemon 发起下载时 Clash Party 必须正在运行；未命中官方缓存的 modules-shrunk 仍会本地生成。
    #
    # 附带一条免得白折腾：`modules-shrunk` 那个 output **任何公共缓存里都不会有** —— 它依赖本机的
    # rootModules，逐机不同。但它只是纯 shell 后处理（modules-closure.sh：按 rootModules 挑模块 +
    # 拷固件 + `depmod -a`），几分钟的活，**不是编译**，所以内核那几百 MB 下完之后本地很快就会结束。
    # ghostty 同理（inputs.ghostty，见 modules/home/ghostty.nix）：它的包只在这个 cachix 上，
    # 而且上游 flake 的 nixConfig 只在直接操作那个 flake 时生效，作为 input 时必须在这儿配一份。
    extra-substituters = [
      "https://noctalia.cachix.org"
      "https://cache.lantian.pub/lantian"
      "https://ghostty.cachix.org"
    ];
    extra-trusted-public-keys = [
      "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
      "lantian:WVGO7vsRMSEN+h7Lp7kv6SAmrkEXgUGbbXm7jMDjBuQ="
      "ghostty.cachix.org-1:QB389yTa6gTyneehvqG58y0WnHjQOqgnA+wBnpWWxns="
    ];
  };

  # 系统里唯一的 swap 就是这块 zram（内存里压缩出来的块设备）：本机磁盘上没有 swap 分区，
  # hardware-configuration.nix 的 swapDevices = [ ] —— 所以 free 里那 15Gi 交换全是它。
  # DiskSize 默认 = 50% 物理内存、zstd、priority 5；它不预留内存（空闲只占 ~20KB 内核内存），
  # 真实容量受物理内存限制（zstd 一般 2.5~3.5:1，全填满约吃 5Gi），作用是吸收内存尖峰、
  # 推迟 OOM，而不是"多出来一块内存"。代价见 AGENTS.md 第 8 节第 18 条：**不能休眠**。
  zramSwap.enable = true;

  # zram 场景的配套调优：压缩一页内存比丢一页 page cache 划算，而默认的 60 是"尽量别用 swap"
  # 时代的取值，会让内核倾向丢弃文件缓存、反而不去压冷匿名页，等于把 zram 闲置着。
  boot.kernel.sysctl."vm.swappiness" = 100;

  environment.systemPackages = with pkgs; [
    git
    neovim
  ];
  # obsidian / feishu 也是 unfree（闭源 Electron 应用），加包时别忘了同步这个白名单。
  # wechat 曾经也在这个表里：现在它取自 pkgsUnstable（modules/home/wechat.nix），
  # 那份 unfree 放行跟着 flake.nix 里的 pkgsUnstable.config 走，别在这儿重复加。
  nixpkgs.config.allowUnfreePredicate = pkg:
    builtins.elem (lib.getName pkg) [
      "google-chrome"
      "obsidian"
      "feishu"
      "claude-code"
      "opencode"
      # VS Code（1.146.0，版本自己顶上去了，见 modules/home/vscode.nix）。
      "vscode"

      # Antigravity CLI（命令 `agy`）：另一条产品线（1.x），自 pin 上游 flat 二进制，
      # meta.license 在模块里显式写 unfree。见 modules/home/ai/antigravity-cli.nix。
      "antigravity-cli"

      # VMware Workstation（宿主）：闭源二进制，meta.license = unfree 且
      # redistributable = false。个人用途自 2024-11 起免费（Broadcom 改过 EULA），
      # nixpkgs 仍按闭源标 unfree，所以照样要在这里放行。见 modules/nixos/vmware-host.nix。
      "vmware-workstation"

      # DBeaver **Enterprise Edition**：付费闭源，需要自己填 license key。
      # 注意别和 nixpkgs 的 dbeaver-bin 混 —— 那个是 CE、Apache-2.0、不用放行。
      # 见 modules/home/dbeaver-ee.nix。
      "dbeaver-ee"

      # ToDesk（远程桌面）：闭源二进制，自己 pin 上游 5.x deb（nixpkgs 那份 4.7.2.0
      # 不支持 Wayland），meta.license 在模块里显式写成 unfree，所以这里要放行。
      # 见 modules/nixos/todesk.nix。
      "todesk"
    ];

  # pnpm 10 在 nixpkgs 里被标成 insecure（一批 CVE），不放行会**直接求值失败**：
  #   error: Package ‘pnpm-10.34.0’ is marked as insecure
  # 连带 `nix eval` / `nr` / `nb` 全部跑不动，所以必须显式放行。
  #
  # 为什么宁可放行也不升到默认的 pnpm 11：iot-edge-ui 是 pnpm workspace，锁文件是
  # lockfileVersion 9.0（pnpm 9/10 写的格式），11 会把它升级重写成 10.0 ——
  # 在共享仓库里就是一条无关的 diff。详见 modules/home/devtools.nix 里 pnpm_10 那段注释。
  #
  # 代价：这些 CVE 是真实存在的，放行等于自担风险（pnpm 只在本地开发时跑，
  # 不是常驻服务，暴露面有限）。要撤销放行有两条路：
  #   1) 等 nixpkgs 把 pnpm 10 的 knownVulnerabilities 清掉（补丁版本出来后自然会清）；
  #   2) 工程锁文件迁到 10.0 之后改用 pnpm 11，然后把这一行删掉。
  # 别用 NIXPKGS_ALLOW_INSECURE=1 环境变量糊过去：那只对单次调用生效，
  # 换个人 / 换个 shell 就又炸，而且 nix-daemon 根本不继承 shell 变量。
  nixpkgs.config.permittedInsecurePackages = [ "pnpm-10.34.0" ];
}
