---
type: integration
title: 本地服务：docker compose 后端与 ollama 本地推理
description: 常驻后端为什么走 deploy/ 的 compose 而不是 NixOS service、compose 与 scripts 的统一约定（回环绑定、仓库外数据目录、镜像前缀、钉版本）、bind mount 的 uid 属主坑，以及 ollama 反向选择 NixOS 模块的理由（ROCm 设备权限、rocmOverrideGfx、DynamicUser）。核心取舍是"服务在 docker、推理在 NixOS"。
tags: [docker, compose, mosquitto, redis, ollama, rocm, services]
verified:
  - by: openwiki/0.9.0
    at: 2026-12-22T03:54:26.146Z
sources:
  - id: openwiki-source-7c429d6d60d6dc0e55f552e5
    resource: repo://deploy/hindsight/docker-compose.yml
  - id: openwiki-source-b27277c4c20bffb3b24e3d65
    resource: repo://deploy/hindsight/Dockerfile
  - id: openwiki-source-b22d1ee1bc40f47383eb29c7
    resource: repo://deploy/mosquitto/config/mosquitto.conf
  - id: openwiki-source-49104cceb4ebd7da86bab303
    resource: repo://deploy/mosquitto/docker-compose.yml
  - id: openwiki-source-12b237cecbce22fcb4346584
    resource: repo://deploy/redis/docker-compose.yml
  - id: openwiki-source-ec3e38afd612080de73439bf
    resource: repo://modules/home/iot.nix
  - id: openwiki-source-a08697702befb8e04e741ad5
    resource: repo://modules/nixos/ollama.nix
  - id: openwiki-source-e7e4756e768c1aceb204602b
    resource: repo://scripts/hindsight.sh
  - id: openwiki-source-0f066bd88325cd0de844f985
    resource: repo://scripts/mqtt.sh
  - id: openwiki-source-3a3771aed01c43d3585ec557
    resource: repo://scripts/redis.sh
generated: { by: "opencode", at: "2026-12-22T03:54:26.146Z" }
---

# 本地服务：两种常驻进程，两条路

这台机器上跑着一堆常驻后端，但它们**刻意用了两种不同的部署方式**，分界线不是"新旧"而是"需不需要设备权限"：

| 服务 | 方式 | 为什么 |
| --- | --- | --- |
| MQTT broker（mosquitto） | `deploy/mosquitto/` docker compose | 纯网络进程，无硬件依赖；换个版本只需改一行 image tag，不用 rebuild 系统 |
| Redis | `deploy/redis/` docker compose | 同上，且持久化格式与版本强绑，容器化让升级/回退只是换镜像 |
| Hindsight 项目记忆 | `deploy/hindsight/` docker compose | OpenCode 2 和 Codex 可共用一个本地 API，数据库与向量模型缓存独立于客户端 |
| Ollama | `modules/nixos/ollama.nix`（NixOS 模块） | 要用 GPU：模块已经处理好 ROCm 需要的设备权限与沙箱，在 docker 里得手工映射设备 |

这是本页的核心取舍。两条路的**共用不变量**是一致的：**只监听 `127.0.0.1`、不开防火墙端口**。需要局域网访问时再显式放宽——这个默认值让"临时起个服务试试"永远不会意外暴露到公网。

## 为什么普通服务不放 NixOS service

`services.mosquitto` / `services.redis` 当然能跑，但代价是：

- **系统级配置**：端口、认证文件、持久化目录、用户，每一项都要进 `/etc`，改一次要 `nixos-rebuild`。
- **状态在系统分区**：数据目录由 systemd 管，与"我想把数据放在 `~/data` 里好备份"冲突。
- **版本升级 = 改 flake**：想试 Redis 8.11 得动 `flake.lock`。

compose 路线的收益就是这些成本的反面：配置跟着 compose 文件走、数据在自家目录、换版本改一行 tag、`restart: unless-stopped` 让它在开机/崩溃后自己回来。

## compose 文件的五条约定

`deploy/mosquitto/docker-compose.yml` 与 `deploy/redis/docker-compose.yml` 形状一致，读到新文件时按这五条对照：

1. **镜像一律带 `docker.m.daocloud.io/` 前缀**——这是国内镜像加速，等价于 Docker Hub 官方库。注意 **library 镜像要写成 `docker.m.daocloud.io/library/<image>`**（`redis` 属 library，`eclipse-mosquitto` 不属），写错了会拉不到。
2. **端口只绑回环**：`"127.0.0.1:1883:1883"` 而不是 `"1883:1883"`。少了 `127.0.0.1:` 前缀，Docker 会直接改写 iptables 把端口开到局域网，**绕过 NixOS 防火墙**。
3. **数据 bind mount 到仓库外的 `~/data/<服务>`**：`/home/keith/data/redis:/data`。数据不进仓库（否则 `git status` 常年脏、还容易误提交），容器删了数据还在。
4. **`restart: unless-stopped`**：开机自起，但被手工 `stop` 之后不会自己爬回来（这正好是调试时想要的语义）。
5. **镜像版本钉死，不用 `latest`**：Redis 那条注释写得很清楚——8.x 的 license 是 RSALv2/SSPLv1 双许可，且小版本会改 RDB/AOF 格式兼容性，跨大版本一旦降级，旧数据卷可能直接起不来（7.x 的数据 8.x 能读，反之不行）。

### 各自的参数取舍

**mosquitto**（`deploy/mosquitto/config/mosquitto.conf`）：`allow_anonymous true`（本地开发图省事）、`persistence false`（重启容器消息清空，需要留存再开 persistence 并挂 volume）、额外暴露 9001 给浏览器 WebSocket 调试用，不用可以删。

**redis**（`deploy/redis/docker-compose.yml` 的 `command`）：`--appendonly yes` 让 Redis 自己管持久化（不加这条，无参数启动的容器重启即清空）；`--maxmemory 512mb --maxmemory-policy allkeys-lru` 是刻意的上限——本机唯一 swap 是 zram，真吃满内存时"先 LRU 驱逐 key"比"把机器拖进 OOM"好。无密码时 Redis 会打一条 "accept connections from any IP" 的告警，那说的是进程本身不受限，**实际可达范围由 ports 绑定决定**，不是安全问题。

## `scripts/*.sh` 的统一形状

Hindsight 从已加载记忆模型环境变量的终端运行 `scripts/hindsight.sh up`。`scripts/hindsight.sh ps` 可查看健康状态，`logs` 查看日志。API 只发布在 `127.0.0.1:8888`；`~/data/hindsight` 同时保存 pg0 数据库和模型缓存。容器从 DaoCloud 的 Python 基础镜像构建，部署固定版本的 Hindsight API，在 CPU 上生成向量。记忆提取模型单独配置，不等于客户端聊天时选择的模型。

`scripts/mqtt.sh` 与 `scripts/redis.sh` 是同一个模板（照着复制改路径即可）：

```bash
COMPOSE_FILE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/deploy/mosquitto/docker-compose.yml"
case "${1:-up}" in
  up) shift 2>/dev/null || true; docker compose -f "$COMPOSE_FILE" up -d "$@" ;;
  *)  docker compose -f "$COMPOSE_FILE" "$@" ;;
esac
```

三个设计点：

- **用 `-f` 指定文件而不是 `cd` 进目录**：`docker compose` 默认要求 cwd 里有 `docker-compose.yml`，用 `-f` 才能从任何地方调用。
- **路径从 `BASH_SOURCE` 反推仓库根**：脚本被软链进 `~/.local/bin` 后 `$0` 可能不可靠，`BASH_SOURCE` 是稳妥的那一个。
- **`${1:-up}`**：不带参数 = 起服务（最常用的动作），其它子命令（`down`/`restart`/`logs`/`ps`）原样透传给 compose，不用为每个动词写一个分支。

脚本**不会**被 nix 自动装进 PATH，要手工软链（`scripts/` 那一层是"手工小工具"的约定）。

### bind mount 的 uid 属主坑

Redis 镜像以 **uid 999** 运行。主机路径的属主按 uid 数值解析，而本机 uid 999 恰好是 NetworkManager 的伪用户 `nm-iodine`（在容器里显示成 `redis`）。

- 目录由 docker **首次创建**时属主就是它，所以**不需要**预先 `chown`。
- 副作用：`~/data/redis/appendonlydir` 是 700，`keith` 读不到。日常用 `docker exec redis redis-cli` 就够；想从主机直接看 dump 文件就得 `chown -R 1000:1000`，但**容器重启后会还原**，别依赖它。

`~/data/*` 全部**不在版本库内**，也不受 nix GC 管——它是真正的持久数据，备份靠自己。

## 反向选择：Ollama 为什么在 NixOS 模块

`modules/nixos/ollama.nix` 的四条理由，任何一条单独都足以放弃 docker：

- **设备权限由模块接管**：ROCm 要 `/dev/kfd`、`/dev/dri`，还要把服务用户加进 `render` 组。NixOS 模块连 `DynamicUser` 沙箱一起配好了；docker 里这些要手工 `--device` 映射 + 组权限，漏一个就是"跑起来了但是 CPU"。
- **`rocmOverrideGfx` 是模块选项**：本机是 Radeon 780M，实际是 **gfx1103**，不在 ROCm 官方支持列表里，不覆盖会报 `no compatible GPUs`。冒充同代独显 gfx1100（`"11.0.0"`）是社区对 780M 验证过的做法。docker 里对应的是手设 `HSA_OVERRIDE_GFX_VERSION`，能用但更容易漏。
- **包必须显式选后端**：26.05 的模块删掉了 `acceleration` 选项，改用 `package`。**不要依赖默认的 `pkgs.ollama`**——它只在全局开了 `nixpkgs.config.rocmSupport` 时才等价于 ROCm 版，否则会**静默退回 CPU**。所以写了 `package = pkgs.ollama-rocm`。
- **核显默认为被丢弃**：Ollama 日志里那句 `dropping integrated GPU` 就是它主动不用核显。必须 `OLLAMA_IGPU_ENABLE = "1"`，否则 780M 明明被识别成 gfx1100 也会 100% CPU。

另外两个运行参数：`OLLAMA_KEEP_ALIVE = "30m"`（默认 5 分钟卸载模型，补全场景下每次输入都要重新加载，体验很差）；`host = "127.0.0.1"`、`port = 11434`——和 docker 那边同一个回环策略。

**模型目录刻意不搬**：留在 `/var/lib/ollama/models`，由 systemd `StateDirectory` 管，重启不丢。搬到 `~/data/ollama` 的诱惑是"和其它服务数据放一起"，但该服务是 `DynamicUser`，bind 路径的属主/权限很容易写不进去——这类坑的修法（`ReadWritePaths`、`StateDirectory`）不如直接不搬。

## 一处已知的文档漂移

`modules/home/iot.nix` 的注释里提到“mysql / redis 同套路，见 deploy/”，说明的是部署方式；仓库未提供 MySQL 的 compose 文件。客户端包和服务端部署位置是两回事，以 `deploy/` 的实际清单为准。

## 客户端在哪儿

服务端在 docker，**客户端在 home 层**：`mqttui`、`mosquitto`（只要 `mosquitto_pub`/`mosquitto_sub`）、`redis`（只要 `redis-cli`）、`mbpoll`、`socat`、`picocom`——清单与各自的理由见 [命令行工具分组](../apps/cli-tool-groups.md)。客户端版本别和服务端容器差太远。

## 相关内容

- [命令行工具分组](../apps/cli-tool-groups.md) —— iot.nix / network.nix 的客户端与 ardm
- [系统基础层](../systems/system-foundation.md) —— 防火墙、zram（`maxmemory` 那条取舍的背景）
- 加入新服务的形状：一个 `deploy/<name>/docker-compose.yml` + 一个从 `scripts/mqtt.sh` 复制改路径的 `scripts/<name>.sh`
