# 文件

- [flake 装配：输入、参数注入与两个 nixpkgs](flake-composition.md) - 单 host 单用户的装配全貌：九个 input 各自的 follows 决定与可观测后果、specialArgs 与 home-manager.extraSpecialArgs 的双路传递必要性、pkgsUnstable 独立实例的边界，以及 outputs 里 nixosSystem 的接线方式。
- [主机层：nixos-adol 的引导、网络与用户](host-configuration.md) - hosts/nixos-adol 到底承担什么——imports 清单即启用开关、systemd-boot 的代际保留、用户组与特权 wrapper 的配对、extraHosts 读仓库外文件带来的 --impure 契约、locale 与 stateVersion，以及硬件描述文件该不该动。
