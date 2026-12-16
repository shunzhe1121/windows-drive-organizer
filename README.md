# windows-drive-organizer

一个 Agent Skill（SKILL.md 格式，Claude Code、Claude、Codex 等都能用），用来整理 Windows 上任意一块盘，包括系统盘、数据盘和移动盘：
- 先过一遍带走完整性清单，确认换电脑不会丢东西。
- 个人数据集中到一个带走区。
- 软件和游戏用隐藏目录联接归拢，不改注册表；支持跨盘迁移（复制、校验、再删除），内置系统路径保护。

## 安装

把整个 `windows-drive-organizer/` 文件夹放进 Agent 的 skills 目录，例如 Claude Code 的 `~/.claude/skills/`。

## 只用脚本

1. 参照 `scripts/plan.example.csv` 写一份 `plan.csv`。可以放在脚本旁边，也可以放在别处，运行时用 `-Plan` 指定。
2. 关掉涉及的程序。
3. 依次双击 `0-preview.bat`（预览，含全部检查）、`1-run.bat`（执行）、`2-verify.bat`（自检）；要撤销就运行 `9-undo.bat`。

## 文件

- `SKILL.md`：流程、目录模板、红线。
- `references/carry-away-checklist.md`：换电脑带走完整性清单。
- `references/compatibility.md`：盘的角色、跨盘迁移、不能用联接的情况、内置的“别碰”名单。
- `scripts/`：迁移脚本和双击入口。
