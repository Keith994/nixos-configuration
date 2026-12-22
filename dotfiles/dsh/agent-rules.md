# DSH 补充

- `lead` 按需分工，先 `list_agents`，用 `send_message` 复用成员（包括 `inactive`）。缺角色才 `subagent`；模型从 `list_subagent_models` 选，复核默认只读，等待用通知。
- 多步 Git 任务的计划、验收和交接放 `.docs/<任务>/`，小改动跳过。整个 `.docs/` 共用一个本地 Git 仓库：已有跟踪文件或不明内容先询问；写前用 `git check-ignore -q .docs/` 确认忽略，必要时在 `git rev-parse --git-path info/exclude` 所指文件添加 `/.docs/` 并复查，再首次 `git init .docs`。
- 提交记录前确认 `git -C .docs rev-parse --show-toplevel` 正是本项目的 `.docs`；只提交本任务的非敏感记录，不推送。
