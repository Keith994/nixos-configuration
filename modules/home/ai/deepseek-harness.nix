{ pkgs, config, ... }:

let
  # 真正启动 dsh 的内部脚本。
  # 这个脚本是在 `npx --package=...` 创建好的环境里运行，
  # 此时 command -v dsh 会找到 npm 包里的 dsh。
  # 这里的 node 是外层 `fnm exec` 放进 PATH 的官方 node（见下面 wrapper 的 text）。
  dshRunner = pkgs.writeShellScript "dsh-runner" ''
    entry="$(readlink -f "$(command -v dsh)")"

    exec node \
      --expose-internals \
      "$entry" \
      "$@"
  '';

  # `dsh plugin` 会把参数转发给 profile 目录里的 pnpm，pnpm 必须在 dsh 进程的
  # PATH 上。但 pkgs.pnpm 自己带一份 node，直接加进 runtimeInputs 会按 PATH 顺序
  # 遮蔽 fnm 给出的官方 node（dsh 的宿主层只认官方构建的 node），所以只暴露它的 bin。
  pnpmOnly = pkgs.symlinkJoin {
    name = "pnpm-only";
    paths = [ pkgs.pnpm ];
    postBuild = ''
      rm -f $out/bin/node $out/bin/npx $out/bin/corepack
    '';
  };

  dsh = pkgs.writeShellApplication {
    name = "dsh";

    # 这里**刻意不放任何 node**：dsh 的宿主层只认官方构建的 node，nixpkgs 自己编的
    # node 会让它在宿主准备阶段硬失败（原因与实测见仓库 AGENTS.md 第 7 节），所以 node
    # 一律用 fnm 取（`fnm exec --using=...`，默认 26，可用 DSH_NODE_VERSION 覆盖）。
    # gcc / python3 / gnumake 是给 node-gyp 用的：像 dsh-better-sidebar 依赖的
    # node-pty 这类包要在安装时现场编译原生模块。它们只在 wrapper 的 PATH 上，
    # 不进全局环境（devtools.nix 里那个 nixpkgs 的 nodejs 24 与 dsh 无关）。
    runtimeInputs = with pkgs; [
      fnm
      coreutils
      pnpmOnly
      gcc
      python3
      gnumake
    ];

    text = ''
      # dsh 0.2.x 的宿主层（dsh-app-boot 的 installRuntimeInterception）用原生
      # node-addon-require-builtin 反汇编运行中 node 的机器码来定位 V8 getter，
      # 因此只认官方发布的 node 二进制；nixpkgs 自己编的 node 会以
      #   node-addon-require-builtin unsupported: Unsupported/no-getter
      #   (x64 sysv getter is not a recognized this->field accessor)
      # 硬失败（nodejs-slim-24.19.0 与 nodejs-26.8.2 都实测过）。所以 node 一律由
      # fnm 提供，不再看调用者 PATH 上是什么，见仓库 AGENTS.md 第 7 节。
      dsh_node="''${DSH_NODE_VERSION:-26}"

      if ! node_version_out="$(fnm exec --using="$dsh_node" -- node --version 2>&1)"; then
        echo "dsh: 无法通过 fnm 取得 Node $dsh_node，而 dsh 只认官方构建的 node。" >&2
        echo "     $node_version_out" >&2
        echo "     装一个官方版本：fnm install $dsh_node" >&2
        echo "     （也可用 DSH_NODE_VERSION 指定别的版本；详见仓库 AGENTS.md 第 7 节）" >&2
        exit 1
      fi

      # 官方 v26 是验证过的版本；别的官方版本未必不行，所以只提醒不拦。
      case "$node_version_out" in
        v2[6-9]* | v[3-9][0-9]*) ;;
        *) echo "dsh: 警告：fnm 给出的 node 是 $node_version_out，dsh 只在官方 Node 26 上验证过。" >&2 ;;
      esac

      # npx 与 runner 里的 node 都在这一个 fnm 上下文里解析，保证是同一个官方 node。
      exec fnm exec --using="$dsh_node" -- npx \
        --yes \
        --package=@deepseek-ai/dsh@0.3.0-rc.4 \
        -- ${dshRunner} "$@"
    '';
  };

  # `dsh web` 没有内置 daemon / service 模式，用 systemd user 服务常驻。登录时
  # Clash Party 通常还没起来，所以先最多等 60s 让 mixed-port 10800 进入监听，再
  # 决定是否注入代理环境；等不到就直连启动（DeepSeek 官方 API 直连可用，只有
  # web_fetch / web_search 这类需要过墙的请求会失败）。
  #
  # --no-open：服务在登录早期由 systemd 拉起，没有可靠的合成器/浏览器环境；
  # 启动 URL 带一次性 token，从 journal 取（见下面的 dsh-web-url）。
  dshWeb = pkgs.writeShellApplication {
    name = "dsh-web";
    runtimeInputs = [ pkgs.coreutils pkgs.netcat ];
    text = ''
      proxy="http://127.0.0.1:10800"
      no_proxy="localhost,127.0.0.1,::1,192.168.0.0/16,10.0.0.0/8,172.16.0.0/12"

      for ((i = 0; i < 60; i++)); do
        if nc -z 127.0.0.1 10800 2>/dev/null; then
          export http_proxy="$proxy" https_proxy="$proxy" all_proxy="$proxy"
          export HTTP_PROXY="$proxy" HTTPS_PROXY="$proxy" ALL_PROXY="$proxy"
          export NO_PROXY="$no_proxy" no_proxy="$no_proxy"
          break
        fi
        sleep 1
      done

      exec ${dsh}/bin/dsh web --no-open --port 3080
    '';
  };

  # 每次重启 `dsh web` 都会换一个 launch token，所以从 journal 里取最新一条启动
  # URL。默认交给 xdg-open，`--print` 只打印（方便复制到别的设备/浏览器）。
  dshWebUrl = pkgs.writeShellApplication {
    name = "dsh-web-url";
    runtimeInputs = with pkgs; [
      systemd
      gnugrep
      gnused
      xdg-utils
    ];
    text = ''
      url="$(journalctl --user -u dsh-web.service -o cat --no-pager 2>/dev/null \
        | grep -o 'dsh web: http[^ ]*' \
        | tail -n 1 \
        | sed 's/^dsh web: //')"

      if [ -z "$url" ]; then
        echo "dsh-web-url: journal 里没有 dsh-web.service 的启动 URL（服务还没跑过？）" >&2
        echo "  查看状态：systemctl --user status dsh-web.service" >&2
        exit 1
      fi

      if [ "''${1:-}" = "--print" ]; then
        printf '%s\n' "$url"
      else
        exec xdg-open "$url"
      fi
    '';
  };
in
{
  home.packages = [
    dsh
    dshWebUrl
  ];

  home.sessionVariables = {
    DSH_HOME = "${config.xdg.dataHome}/deepseek-harness";
  };

  # CLI 和 Web 共用 $DSH_HOME 的用户指令，不影响其他 AI 工具。
  xdg.dataFile."deepseek-harness/AGENTS.md".text = ''
    ## Context and Skill Efficiency

    - Load skills only when directly relevant to the current task.
    - Reuse already loaded skill instructions within the current
      context. Do not reload them unless their content has changed,
      become unavailable, or is incomplete.
    - After context compaction, reload only the skills required
      for the remaining work.
    - Avoid loading multiple skills with overlapping instructions.
    - Assign skills according to agent responsibilities.
    - Pass only task-relevant context to subagents.
    - Prefer targeted file reads, searches, and diffs.
    - Avoid repeatedly reading unchanged files or reproducing
      large tool outputs.
    - Summarize lengthy diagnostic results and retain only
      actionable findings.
    - Skip optional workflow skills for trivial tasks.
    - Preserve correctness and verification requirements.

    ## Agent Orchestration and Token Efficiency

    Respect user instructions, safety policies, permission boundaries, and the active planning mode. The following orchestration rules apply only to the root agent (`lead`).

    ### Roles and Lifecycle

    - Use four roles under Harness:
      - `lead`: Requirements, decomposition, model selection, delegation, integration, and final acceptance.
      - `implementer`: Relevant exploration, code changes, and configuration changes.
      - `tester`: Test design, test files, and verification within the requested scope.
      - `reviewer`: Read-only by default. Check correctness, regressions, and risks.
    - Create subagents lazily. Maintain at most one reusable subagent per role within the current root session tree. Never initialize the entire team upfront.
    - Handle simple questions, trivial changes, and tasks where delegation costs exceed its benefits directly.
    - Before delegating, check known members or use `list_agents`. Reuse existing members through `send_message`, providing only the task delta.
    - Treat `inactive` as idle and resumable. Never recreate an agent merely because a new turn started, its previous task completed, or it became idle.
    - Use `subagent` only when the role is missing or confirmed unrecoverable. Assign a stable role name. Reuse suitable existing agents under other names without recreating them.
    - If resumption fails, report the cause before proceeding. Avoid replacement loops and temporary exploration agents.
    - Activate `tester` and `reviewer` only when needed. Avoid redundant exploration or repeated reading of the same material across agents.

    ### Model Selection

    - Select authorized models from `list_subagent_models` based on task complexity, risk, context length, and known routing costs.
    - Discover models on first use or when authorization changes. Reuse known results across turns.
    - Prefer the lowest-cost capable model for routine implementation, testing, and low-risk checks.
    - Use stronger authorized models for complex cross-module changes, difficult debugging, or high-risk reviews. Briefly justify the choice.
    - Specify `provider` and `model` explicitly at creation. Set `reasoning_effort` when supported and appropriate.
    - Never assume unknown pricing or request repeated approval for already authorized model choices.
    - Choose models according to each role's expected workload. Preserve existing models and context to encourage cache reuse.
    - `send_message` delegates work only. Change an existing agent's model only through a supported model-switching tool. Otherwise, handle escalated work in `lead` without recreating agents solely to switch models.

    ### Delegation and Context Management

    - Initial delegation must include the objective, essential context, read/write boundaries, and acceptance criteria.
    - Follow-up delegation should contain only changes, relevant file paths, failure evidence, and next actions.
    - Avoid copying entire parent conversations, complete files, or lengthy logs.
    - Prefer resumable `subagent` instances. Avoid non-resumable backends and `subagent_fork` unless the task explicitly requires them.
    - Assign disjoint write scopes for parallel work. Allow only one writer per file at a time, including bulk-editing tools.
    - Parallelize independent tasks only. Start dependent testing and review after the relevant implementation is complete.
    - Never duplicate delegated work that is still in progress.
    - For multi-step collaboration, use a shared task board when useful to track ownership, write scopes, and dependencies. Continue role-based coordination if no board is available.
    - Use `workflow` only when explicitly requested or when large-scale orchestration requires it.

    ### Completion and Verification

    - Collect required results, inspect the final diff, and verify key evidence.
    - Respect the user's verification scope. Never claim unexecuted tests passed.
    - When only waiting for results, yield the current turn and resume on notification. Avoid status polling and duplicate completion reports.

    ### Subagent Behavior

    When running as a subagent:

    - Execute only the assigned role and task.
    - Never spawn additional subagents or start workflows.
    - Return concise findings, changed file paths, essential verification evidence, risks, and unresolved issues.
    - Omit full logs and unnecessary narration.
    - End the turn when complete and remain available for subsequent delegation.

    ## AI Work Records

    These rules apply to all agents, delegated tasks, and skills.

    ### Storage and Organization

    - Store all intermediate AI artifacts under `.docs/` at the project repository root, using one independent local Git repository for the entire directory.
    - Organize records by task under `.docs/<task-name>/`, including requirements, research, designs, plans, checklists, progress, reviews, remediation, verification evidence, handoffs, and retrospectives.
    - Place skill-specific directories under `.docs/` as well, such as `.docs/superpower/`. Never create separate repositories for individual tasks or skills.
    - Keep intermediate records out of project `docs/`, `tasks/`, README files, and project specifications.
    - For multi-step tasks, record the plan and checklist before implementation. Update progress, verification results, and remaining work at each stage. Read existing records before resuming.
    - Skip dedicated records for trivial changes. Leave legacy files in place. Maintain formal deliverables according to project requirements.

    ### Repository Initialization

    Run all initialization checks from the project repository root.

    1. Check whether the project repository tracks anything under `.docs/`. If it does, or if first-time initialization encounters unfamiliar existing content, ask before taking ownership.
    2. Before writing, verify that the entire directory is ignored:

       ```sh
       git check-ignore -q .docs/
       ```

    3. If ignored, continue. Otherwise, append only `/.docs/` to the file resolved by:

       ```sh
       git rev-parse --git-path info/exclude
       ```

    4. Repeat the ignore check. If it still fails, stop record creation and report the issue.
    5. On first initialization, run `git init .docs`. Reuse the independent repository thereafter.

    ### Commit Discipline

    - At the end of each stage, verify that `git -C .docs rev-parse --show-toplevel` resolves exactly to the project's `.docs/` directory.
    - Stop before staging or committing if the repository root does not match.
    - Use `git -C .docs` to stage and commit only records changed by the current task.
    - Never include unrelated changes, secrets, credentials, or sensitive data.
    - Never push the records repository.
    - Never stage or commit AI work records in the project repository.
  '';

  # 常驻 Web UI。挂 graphical-session.target 而不是 default.target：这台机器开了
  # linger（user manager 随开机启动），挂 default.target 会在登录前就起来 —— 那时
  # Clash Party 还没被 niri / umbriel 拉起来，代理探测必然落空，进程只能直连到最后。
  # 两个会话都会拉起 graphical-session.target，随会话停止也一起收掉。
  # 端口被手动实例占用时 systemd 会按默认 StartLimit 重试几次后放弃，不会无限刷。
  systemd.user.services.dsh-web = {
    Unit = {
      Description = "DeepSeek Harness Web UI";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = "${dshWeb}/bin/dsh-web";
      Environment = [
        "DSH_HOME=${config.xdg.dataHome}/deepseek-harness"
      ];
      Restart = "on-failure";
      RestartSec = "5s";
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };
}
