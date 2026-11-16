{ ... }:

{
  # 蓝牙（本机是 MT7922 组合卡：Wi-Fi 走 mt7921e/PCIe，蓝牙是同一模块上的 USB 功能，
  # 由 btusb + MediaTek 的 btmtk 固件驱动）。这里只放「连接响应 / 稳定性」这层，
  # 面板、图标、开关由 noctalia 消费，不在这里配。
  hardware.bluetooth = {
    enable = true;

    # 写进 /etc/bluetooth/main.conf（键名以 BlueZ 5.86 的 src/main.conf 为准，
    # 写错键 bluetoothd 只会静默忽略，不会报错）。
    settings = {
      General = {
        # 常驻可被连接：内核把 page scan 窗口调密，键鼠按下/唤醒主机时不用等一个
        # 稀疏的扫描周期，主观上就是「连得快」。代价是适配器待机功耗略升。
        FastConnectable = true;
      };

      Policy = {
        # 断链后的自动重连。默认是 7 次、间隔 1,2,4,8,16,32,64 秒 —— 到后面每次要
        # 干等 64 秒才试一次，鼠标垫一挡或离开两分钟，回来可能得等一分钟才恢复。
        # 这里改成「多试几次、间隔封顶 16 秒」：断链后最坏 16 秒内必定再试一次。
        ReconnectAttempts = 15;
        ReconnectIntervals = "1,2,4,8,16";
      };
    };

    # /etc/bluetooth/input.conf：键鼠这类 HID 设备走的 input profile。
    input.General = {
      # 走用户态 UHID 而不是内核 HIDP：断链/唤醒后的重连统一由 bluetoothd 管，
      # 不会出现内核 HIDP 那种「设备节点还挂着但收不到输入」的僵死状态。
      # BlueZ 5.86 默认值本来就是 true，显式写出来是为了钉住它。
      UserspaceHID = true;

      # 0 = 空闲不断开。键鼠「用着用着卡一下」最常见的成因就是被空闲断开后重连，
      # 所以这一项必须保持 0。
      IdleTimeout = 0;
    };
  };

  # 稳定性里最关键的一条：关掉 btusb 的 USB 运行时自动挂起。
  # 本机蓝牙是 USB 功能（0489:e0f5 "Wireless_Device"，默认 power/control=auto、
  # autosuspend 延迟 2s）：空闲两秒后功能被挂起，第一个包要先 resume 才能发出去
  # （延迟尖峰），resume 失败就表现为 hci0 消失 / `command tx timeout`，
  # 只能 `systemctl restart bluetooth` 救回来。代价只是待机功耗略高。
  boot.extraModprobeConfig = ''
    options btusb enable_autosuspend=0
  '';

  # 双保险：模块参数只管 btusb 自己发起的 runtime PM，这里再用 udev 把这块 USB 功能的
  # power/control 钉成 on，内核在这条链路上也不再自动挂起。
  # 换网卡（idVendor/idProduct 变了）这条会静默失效，届时按 `lsusb` 改或直接删掉。
  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="0489", ATTR{idProduct}=="e0f5", TEST=="power/control", ATTR{power/control}="on"
  '';

  # bluetoothd 崩了别让它一直躺着：单元是 Type=dbus，不给 Restart 时 systemd 只会把它
  # 标成 failed，之后所有蓝牙操作都失败（面板里就是蓝牙开关直接变灰）。
  systemd.services.bluetooth.serviceConfig = {
    Restart = "on-failure";
    RestartSec = 2;
  };
}
