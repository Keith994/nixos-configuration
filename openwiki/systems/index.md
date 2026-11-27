# 文件

- [桌面会话：从 greetd 登录到 noctalia shell](desktop-session.md) - 按「登录进程 → 会话 → 应用」的顺序讲整条链路：greetd 的包装脚本解决了哪两个环境缺失、greeter.toml 为什么只能走 tmpfiles 软链、niri 系统模块与 dotfiles/niri 的分工与 include 顺序、environment 块的作用范围与代理为什么默认注释、fcitx5 的 waylandFrontend 为什么禁止全局 QT_IM_MODULE、启动项顺序与 noctalia 的 wrapper，以及 noctalia 两层配置与 state 层的模板选择。
- [屏幕分享与 portal 后端选择](screen-sharing-portal.md) - 飞书「共享屏幕」选择框弹出来却共享不出画面的完整链路：niri 日志里的 DMA-BUF 格式协商失败证据、为什么 portal-gnome 的 Mutter 路径必然失败、修法为什么只改接口级偏好键而不动 extraPortals、wmenu 选择器的取舍与窗口分享能力的现状，以及一套能跑的验证命令。
- [系统基础层：网络、内核、兼容层与设备特权](system-foundation.md) - modules/nixos 里与桌面无关的那一半：NetworkManager 加防火墙与那几个显式放行的端口（LocalSend + 本机开发用）、zram 作为唯一 swap 及其 swappiness 取舍、CachyOS 内核的 pstate 与"缓存决定一切"的约束、nix-ld 为什么还要额外塞 icu、字体图标包的点名一致性，以及三种设备特权模型（组 / setcap wrapper / systemd 模块自管）的并列对比。
- [终端栈：zsh、starship、ghostty/foot、tmux 与 open](terminal-stack.md) - 终端相关模块如何协作：zsh 的补全与历史取舍、nr/nb/nc/nu 四个别名的代理注入边界、sessionPath 前插带来的 __HM_SESS_VARS_SOURCED 陷阱、starship 的 configPath 必须与落点一致且要能写、ghostty 与 foot 的分工与重载语义、tmux 构建期读配置的三处例外、open 为什么不把程序写进 runtimeInputs。
