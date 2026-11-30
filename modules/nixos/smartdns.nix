# SmartDNS：本机 DNS 缓存 / 分流 / 反污染。只听 127.0.0.1:53，再由 resolv.conf 指过来。
#
# 为什么值得上：本机 /etc/resolv.conf 原先被 Tailscale MagicDNS **独占**
# （/run/resolvconf/exclusive/9999999 tailscale → 100.100.100.100），它的上游就是
# NetworkManager 拿到的 DHCP DNS，实测查 www.google.com 会返回 Facebook 段的污染地址
# （223.5.5.5 → 104.244.42.197、119.29.29.29 → 157.240.7.20、
# 100.100.100.100 → 69.171.235.22），AAAA 还给出 2001::1，而本机没有 IPv6 默认路由
# （只有 tailscale0 的 fd7a:…）—— 这类结果会让客户端先去连一个连不通的地址。
#
# 为什么放系统层而不是 deploy/ 里的 docker：它必须占 host 网络的 127.0.0.1:53，
# 容器得 --network host 才能等价，反而更绕（和 modules/nixos/tailscale.nix 同理）。
#
# 两个依赖 / 代价，改之前先看：
# - 海外 DoH 上游走 clash-party 的 mixed-port 10800（同 modules/home/shell.nix 的 vpn、
#   modules/home/noctalia.nix 的 noctalia-proxy）。代理没起时那几个上游必然失败，但国内组
#   照常应答，不会整体挂掉；代理起来后下一轮查询就恢复，不需要重启 smartdns。
# - force-AAAA-SOA 是整个关掉 AAAA（本机无 IPv6 默认路由）。tailnet 对端都有 100.x IPv4，
#   所以不影响 MagicDNS；将来真要有 IPv6，删那一行并确认 `ip -6 route show default` 非空。
#
# 还需要一条**仓库外**的一次性操作（accept-dns 是运行时偏好，不在 Nix 里）：
#   sudo tailscale set --accept-dns=false
# 不做这一步 Tailscale 会继续用 exclusive 模式独占 /etc/resolv.conf，下面的
# name_servers="127.0.0.1" 会被整体忽略（判断方法：/run/resolvconf/exclusive/ 下还有
# 文件 = 还在独占）。
{ ... }:

  {
    services.smartdns = {
      enable = true;

      settings = {
        # 模块默认是 `bind = ":53"`（0.0.0.0），而 tailscale0 在 firewall.trustedInterfaces 里，
        # 那样等于把递归解析对整条 tailnet 开放 —— 这里只绑回环。
        bind = [ "127.0.0.1:53" ];
        bind-tcp = [ "127.0.0.1:53" ];
        server-name = "adol";

        cache-size = 32768;
        prefetch-domain = true;
        serve-expired = true;
        serve-expired-ttl = 86400;
        serve-expired-reply-ttl = 3;
        # 缓存落盘：重启/重登不丢，代价只是 /var/cache/smartdns 一个文件
        cache-persist = true;
        cache-file = "/var/cache/smartdns/smartdns.cache";
        cache-checkpoint-time = 86400;

        speed-check-mode = "ping,tcp:80";
        response-mode = "fastest-ip";
        force-AAAA-SOA = true;

        log-level = "error";
        audit-enable = false;

        # 代理转发口（clash-party 的 mixed-port，和 shell.nix 的 vpn / noctalia-proxy 同一个）
        proxy-server = "http://127.0.0.1:10800 -name clash";

        server = [
          # 国内组：明文 UDP 最快，DoH 那份绕开链路 UDP 投毒
          "223.5.5.5 -group cn"
          "10.10.3.254 -group cn"
          "119.29.29.29 -group cn"
          # Tailscale MagicDNS：accept-dns=false 之后它仍然在 100.100.100.100:53 上应答，
          # 只是不再写 resolv.conf。放进独立组、不进默认组，免得多等一次超时。
          "100.100.100.100 -group ts -exclude-default-group"
        ];

        # 注意：没加 -exclude-default-group 的上游还属于默认组。海外 DoH 全部排除，
        # 所以**默认组只有国内 DNS** —— 这就是「国内站点只参考国内 DNS」的口径：
        # 走代理出口的 DoH 会按出口 IP 拿到海外 CDN 节点，国内域名用它会慢甚至不可达。
        server-https = [
          "https://doh.pub/dns-query -group cn"
          "https://dns.alidns.com/dns-query -group cn"
          "https://dns.google/dns-query -group remote -exclude-default-group -proxy clash"
          "https://dns.cloudflare.com/dns-query -group remote -exclude-default-group -proxy clash"
        ];

        # 只有下面这些后缀（含子域）会问 remote 组；其余一律走默认组（国内）。
        # 漏了某个被墙域名也不会“坏掉”，只是拿回污染地址 —— 直接连不上而已，
        # 而走代理的流量由 mihomo 自己解析，不依赖这里。想加就按 `/域名/组` 继续列。
        nameserver = [
          "/cn/cn"
          # tailnet 名字（含短名经 search 域展开后的 xxx.tail119b56.ts.net）
          "/ts.net/ts"
          "/google.com/remote"
          "/googleapis.com/remote"
          "/gstatic.com/remote"
          "/googleusercontent.com/remote"
          "/youtube.com/remote"
          "/ytimg.com/remote"
          "/openai.com/remote"
          "/anthropic.com/remote"
          "/claude.ai/remote"
          "/x.com/remote"
          "/twitter.com/remote"
          "/facebook.com/remote"
          "/instagram.com/remote"
          "/whatsapp.com/remote"
          "/telegram.org/remote"
          "/t.me/remote"
          "/wikipedia.org/remote"
          "/githubusercontent.com/remote"
          "/githubassets.com/remote"
          "/huggingface.co/remote"
          "/cdn.jsdelivr.net/remote"
        ];
      };
    };

    # openresolv 的 name_servers 是「前置」而不是替换：NM 从 DHCP 拿到的 DNS 还留在后面，
    # 只当 smartdns 挂掉时 glibc 超时兜底用（那时会退回污染结果，但至少不是完全解析不了）。
    networking.resolvconf.extraConfig = ''
      name_servers="127.0.0.1"
      # Tailscale 的 accept-dns 关掉后它不再写 search，tailnet 短名靠这一行补回来
      search_domains="tail119b56.ts.net"
    '';

    # 包自带的单元是 root + Type=forking + Restart=always，本身没有任何沙箱指令；
    # 加一层最小加固，CacheDirectory 同时提供 cache-persist 需要的可写目录。
    #
    # ProtectSystem 只能给 "full"："strict" 会把 /run 一起挂只读，而 ExecStart 里的
    # `-p /run/smartdns.pid` 是包写死的，创建 pid 文件失败 → `status=253` 秒退 →
    # Restart=always 无限重启，此时 resolv.conf 已经指向 127.0.0.1，直连流量全部解析失败
    # （代理里的流量不受影响，因为 mihomo 自己解析域名 —— 看着就像「只有国内访问不到」）。
    systemd.services.smartdns.serviceConfig = {
      CacheDirectory = "smartdns";
      NoNewPrivileges = true;
      ProtectSystem = "full";
      ProtectHome = true;
      PrivateTmp = true;
      # ping 测速要 raw ICMP（root 有 CAP_NET_RAW），选接口要 netlink
      RestrictAddressFamilies = [
        "AF_INET"
        "AF_INET6"
        "AF_NETLINK"
        "AF_UNIX"
      ];
    };
  }
