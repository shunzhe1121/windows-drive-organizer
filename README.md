# windows-drive-organizer

一个 Agent Skill（SKILL.md 格式，Claude Code / Claude / Codex 等通用）：整理 Windows 数据盘，个人数据集中到一个“换电脑整个带走”的文件夹，安装版软件和游戏用隐藏目录联接归拢，不改注册表。

## 安装

把整个 `windows-drive-organizer/` 文件夹放进 Agent 的 skills 目录，例如 Claude Code 的 `~/.claude/skills/`。

## 只用脚本

1. 把 `scripts/` 拷到任意位置，参照 `plan.example.csv` 写一份 `plan.csv`。
2. 关掉涉及的程序。
3. 依次双击 `0-preview.bat`（预览）、`1-run.bat`（执行）、`2-verify.bat`（自检）；要撤销就运行 `9-undo.bat`。

流程、目录模板和红线见 [SKILL.md](SKILL.md)。
