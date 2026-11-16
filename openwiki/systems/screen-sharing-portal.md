---
type: system
title: 屏幕分享与 portal 后端选择
description: 飞书「共享屏幕」选择框弹出来却共享不出画面的完整链路：niri 日志里的 DMA-BUF 格式协商失败证据、为什么 portal-gnome 的 Mutter 路径必然失败、修法为什么只改接口级偏好键而不动 extraPortals、wmenu 选择器的取舍与窗口分享能力的现状，以及一套能跑的验证命令。
tags: [portal, screencast, niri, pipewire, xdpw, feishu]
verified:
  - by: openwiki/0.9.0
    at: 2026-11-12T06:28:46.688Z
sources:
  - id: openwiki-source-f7659af9221e25231878040d
    resource: repo://modules/nixos/niri.nix
generated: { by: "pi", at: "2026-11-12T06:28:46.688Z" }
---

# 屏幕分享与 portal 后端

## 一、症状

飞书里点「共享屏幕」→ 选择框正常弹出、也能选到屏幕 → 选完之后**什么都没有共享出去**。对方看到的是黑屏/静止帧，本机没有任何报错提示。

这类"选择器正常、流没出来"的形态排除了权限与 UI 层，问题在**协商阶段**。

## 二、证据

niri 自己的日志里能看到完整过程（`journalctl --user -b | grep -iE "mutter_screen_cast|pw_utils"`）：

```
record_monitor / record_window 都走到 Connecting -> Paused
sending signal with <node id>
Paused -> Error("no more input formats")
pw error id=2 seq=18 res=-32
```

逐条翻译：

- `Connecting -> Paused` + `node id` 发出去 → portal 请求确实送到了 niri，流也建起来了，**node id 也交给客户端了**。
- `no more input formats` → 死在**格式协商**：libpipewire 在客户端侧求 EnumFormat 交集为空。
- `res=-32` → `EPIPE`，是协商判死后的连带断管，不是 daemon 崩了。

关键推论：**整屏和窗口两种源都失败**，所以跟飞书版本、跟"共享窗口还是共享显示器"都无关。是合成器这侧提供的格式集有问题。

## 三、根因

niri 通过 `org.gnome.Mutter.ScreenCast` 这条路径（也就是 `xdg-desktop-portal-gnome`）建出来的流**只有 DMA-BUF 一种 memtype**：

- EnumFormat 只给 `BGRx` + modifier `DRM_FORMAT_MOD_INVALID`（= 72057594037927935）。
- 飞书内置的 Chromium 交不出能匹配的格式。

上游把它归给 pipewire 的 DMA-BUF 协商 bug（[niri#3145](https://github.com/niri-wm/niri/issues/3145) → [pipewire#5353](https://gitlab.freedesktop.org/pipewire/pipewire/-/work_items/5353)），并说明：**合成器只要提供 SHM 就行了**。

xdpw（`xdg-desktop-portal-wlr`）走的是另一条路——wlr-screencopy：
- niri 实现了 `zwlr_screencopy_manager_v1`，且**支持返回 shm buffer**；
- 于是它给出的流里 DMA-BUF 与 SHM 都有，协商能成。

## 四、修法：只改一个接口级偏好键

```nix
xdg.portal = {
  wlr = {
    enable = true;
    settings.screencast = {
      chooser_type = "dmenu";
      chooser_cmd = "${pkgs.wmenu}/bin/wmenu -p 'Share monitor:'";
      max_fps = 30;
    };
  };

  config.niri."org.freedesktop.impl.portal.ScreenCast" = "wlr";
};
```

四个要点，每个都有个"看起来更直观但其实更糟"的替代写法：

1. **`xdg.portal.config.niri."…ScreenCast" = "wlr"` 是接口级键**。按 `portals.conf(5)`，接口级（`org.freedesktop.impl.portal.ScreenCast`）的键**优先于** `default`。所以只把这一个接口切换给 xdpw，`Screenshot` / `FileChooser` / `RemoteDesktop` 等接口的路由完全不变。
2. **不要 `mkForce xdg.portal.extraPortals`**：`extraPortals` 是**列表合并**，`mkForce` 会把其它模块通过 `+=` 加进来的 portal 一起冲掉。用 `wlr.enable = true` 让模块自己加。
3. **不要改 `config.niri.default = [ "gnome" "gtk" ]`**：那是 nixpkgs 的 `programs.niri` 模块写死的默认值，动它会同时影响 Screenshot / FileChooser 等**所有**接口，为了修一个接口把全部路由打乱。
4. **`chooser_cmd` 必须用 store 绝对路径**（`${pkgs.wmenu}/bin/wmenu`）：xdpw 是 user service，不继承交互式 shell 的 PATH。

`max_fps = 30`：144Hz 屏上共享整屏不锁帧率是纯粹浪费 CPU 与带宽，会议场景 30 帧足够。

## 五、代价（两条，都必须接受）

### 5.1 没有窗口分享了

xdpw 的**窗口**捕获要 `ext-image-copy-capture-v1`，而 niri 26.04 没实现它（`strings $(command -v niri) | grep ext_image_copy` 为空，只有 `zwlr_screencopy_*`）。所以飞书里点「共享窗口」会**退化成整屏**。

原来的 Mutter 路径确实支持 `record_window`，但对飞书**本来也是失败的**（第一节的症状两种源都出现），所以这不算倒退——只是从"有接口但用不了"变成"没有接口但能用"。

要恢复窗口分享得等 niri 实现 `ext-image-copy-capture`。

### 5.2 选择器换成 wmenu

xdpw 自己没有 GUI。`chooser_type = "none"`，或默认找不到 slurp/wmenu/wofi/rofi/bemenu/fuzzel 时，它会**随便挑一个输出**——本机经常热插 HDMI 外接屏，挑错了在会议里没法补救。所以宁可多按一次回车，配 `chooser_type = "dmenu"` + wmenu。

## 六、验证

```bash
# 1. 偏好键真的落到了生成的 conf 里
cat /etc/xdg/xdg-desktop-portal/niri-portals.conf     # ScreenCast 那行应为 wlr

# 2. 重启 portal（保险起见重开会话）
systemctl --user restart xdg-desktop-portal xdg-desktop-portal-wlr

# 3. 共享时该出现 wlr 后端
busctl --user list | grep impl.portal.desktop        # 应含 org.freedesktop.impl.portal.desktop.wlr

# 4. 实时看 xdpw 的起停
journalctl --user -f | grep -i portal-wlr

# 5. 反证：niri 侧不该再出现协商失败
journalctl --user -b | grep -iE "no more input formats|pw error"
```

**一个常见的找错地方**：`xdg.portal.wlr.settings` 是**构建期**生成一个 ini，再用 `--config=` 传给 xdpw 的（nixpkgs 的 `config/xdg/portals/wlr.nix` 覆写了 user service 的 ExecStart）。所以 `~/.config/xdg-desktop-portal-wlr/config` 和 `/etc/xdg/xdg-desktop-portal-wlr/` 里**都不会有文件**，去那儿找会误判成"配置没生成"。

## 七、这类问题的通用排查顺序

值得抽出来复用：

1. **先看合成器日志**，不要先怀疑应用。portal 是中间层，它的日志通常只说"我转发了"，真正判死的是合成器或 pipewire。
2. **区分"没连上"和"连上了但协商失败"**：出现 node id 就说明前半段通了。
3. **看错误码**：`-32`/EPIPE 是结果，`no more input formats` 才是原因。
4. **换后端验证假设**：如果另一条实现路径能成，说明问题在协议能力而不在应用。
5. **只改必需的那一个接口**，不要为了局部问题动全局路由。

## 相关内容

- [桌面会话](desktop-session.md) —— portal 在整条登录链路里的位置，以及 `programs.niri` 模块的其它设置
- [陷阱索引](../operations/known-pitfalls.md) —— 按症状查其它"看起来是应用的问题其实是系统层"的例子
