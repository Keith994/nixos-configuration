# 文件

- [dotfiles 挂载机制：out-of-store 软链与写回](dotfiles-mounting.md) - 本仓库最核心的机制——为什么用 mkOutOfStoreSymlink 而不是 home.file、整目录与单文件的取舍依据（写回型消费者 vs 状态型消费者）、绝对路径写死的代价、rime 为何反而要 activation 拷贝，以及哪些渲染产物刻意不入库。含完整的「文件 → 挂载方式 → 是否需要 rebuild」矩阵。
- [包源与二进制缓存：stable、unstable、上游 flake 与四方 cache](package-sources-and-caches.md) - 「这个包从哪来」的全部规则：默认 26.05、pkgsUnstable 单包覆盖与「直接取上游 flake 的包」三档的标准姿势、unfree 与 insecure 的收窄放行、overlays.pinned 为什么只增不替换，以及 substituter 四源选型——nix-daemon 不继承 shell 代理这件事如何决定了为什么挂直连可达的镜像、nixConfig 为什么不生效、上游 cachix 没命中时为什么只能本地编译、首次激活为什么要手工预取一次。
