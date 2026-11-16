# 文件

- [命令行工具分组：开发、容器、物联网与网络排查](cli-tool-groups.md) - modules/home 里按主题打包的四个工具文件与两个基础层文件各自装什么、为什么这样分组，以及"需要特权的东西不进这里"这条分界线。
- [自打包软件：DBeaver EE、SqlKit 与 npm 系工具](custom-packaged-software.md) - 仓库里五个自己写 derivation 的案例——为什么不用 nixpkgs 的现成包、每个包的坑在哪、升级时要同步改什么，以及它们共同暴露的"仓库外状态"边界。
- [图形应用：浏览器、微信与媒体处理](desktop-applications.md) - GUI 应用的分组规则，以及"什么时候需要额外包一层"的三个真实案例：Chrome/Zen 的 Wayland 与输入法参数、微信的静态 fcitx 插件、mpv 的 mpris 与 mpvpaper 的手动开关。
