# windows-drive-organizer

一个 Agent Skill（SKILL.md 格式，Claude、Claude Code、Codex、DeepSeek 等能读 skill 的 Agent 都能用），用来整理 Windows 上任意一块盘，包括系统盘、数据盘和移动盘。

- **换电脑不丢东西**：先过一遍带走完整性清单，把个人数据集中到一个“带走区”，换电脑只拷这一个文件夹。
- **软件归拢不改注册表**：安装版软件和游戏挪到统一的文件夹，原路径留一个隐藏的目录联接，软件照常能用。
- **安全优先**：同盘迁移就是改名；跨盘迁移先复制、校验，再删原件；内置系统路径保护；所有操作都能撤销。

## 安装

| 用在哪 | 怎么装 |
|---|---|
| Claude Code | 把整个 `windows-drive-organizer/` 文件夹放进 `~/.claude/skills/` |
| Claude（网页或桌面版） | 在技能设置里上传打包好的 `.skill` 或 zip 文件 |
| 其他 Agent | 放进它的 skills 目录；不支持 skill 的，就让它先读 `SKILL.md` |

## 让 Agent 帮你整理

直接对 Agent 说，比如：

- “用 windows-drive-organizer 整理我的 D 盘”
- “我要换电脑了，帮我查查哪些东西要带走”
- “把 C 盘上的大软件挪到 D 盘”

Agent 会按这个顺序做，**要你拍板的地方都会用提问工具问你**：

1. **带走清单**：检查浏览器书签、聊天记录、文献库、SSH 密钥、游戏存档等，逐项告诉你是要拷走、要导出，还是账号同步已经覆盖。
2. **盘点**：列出盘上的内容，分成八类：带走 / 安装版 / 绿色 / 游戏 / 软件数据 / 云同步 / 可清理 / 别碰。
3. **出去向表** → 问你确认。
4. **挪个人数据和绿色软件**。
5. **清理** → 删之前先给你看清单。可再生的（虚拟环境、缓存）和可能不可再生的（自己训练的模型、成片、Agent 记忆）分开列。删的东西先进 `_to_delete` 文件夹，你确认没问题、自己删掉它之后才算真删。
6. **用脚本迁移安装版软件和游戏**；目录被占用时，会先问你能不能关掉占用它的进程。
7. **收尾**：告诉你还要手动做的事，比如重设开机自启、重建 Python 虚拟环境。

需要管理员权限的操作（比如挪系统盘的 Program Files），Windows 会弹出 UAC 确认框，**只能你本人点**。

## 不用 Agent，只用脚本

1. 参照 `scripts/plan.example.csv` 写一份 `plan.csv`，每行一个文件夹：

   | 列 | 含义 |
   |---|---|
   | `Source` | 现在的位置 |
   | `Target` | 要挪去的位置 |
   | `Mode` | `junction`：挪走后在原位置留隐藏联接（安装版软件、游戏、软件数据）；`plain`：只挪，不留联接（绿色软件、个人文件） |
   | `Note` | 备注，随便写 |

2. 关掉涉及的程序。
3. 依次双击：

   | 文件 | 作用 |
   |---|---|
   | `0-preview.bat` | 预览：只做检查，不改任何东西。被保护的路径标 `[SKIP]`，被占用的标 `[WARN]` 并写明是谁 |
   | `1-run.bat` | 执行：已完成的会自动跳过，可以反复跑。遇到占用会问你是否关掉占用进程再试 |
   | `2-verify.bat` | 自检：全是 `[ OK ]` 才算完成 |
   | `9-undo.bat` | 撤销：把所有东西挪回原处 |

   `plan.csv` 放在别处也可以，运行时用 `-Plan` 指定路径。每次运行都会在 `plan.csv` 旁边生成 `log-时间.txt`。

### 命令行参数

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\organize.ps1 -Plan <plan.csv> [参数]
```

| 参数 | 作用 |
|---|---|
| `-DryRun` | 预览 |
| `-Verify` | 自检 |
| `-Undo` | 撤销 |
| `-NoPause` | 不等回车、不提问，靠退出码报结果：0 = 成功，1 = 有失败（给 Agent 和自动化用） |
| `-NoElevate` | 不另开管理员窗口，用当前权限运行 |
| `-Yes` | 直接关掉占用目录的进程再重试。**会丢掉那些程序里没保存的内容**，确认过再用 |

### 可恢复删除

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\quarantine.ps1 -Path 'D:\旧东西','D:\另一个'
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\quarantine.ps1 -Restore 'D:\_to_delete\20261216-120000'
```

东西会被挪进同一个盘的 `_to_delete\时间戳\`，同时生成清单。检查没问题后，自己删掉这个文件夹，空间才会释放；在那之前随时可以还原。

## 常见问题

**`[FAIL]` 说访问被拒绝，可是程序明明没开？**
网盘、压缩软件、任务栏美化工具的 DLL 会被资源管理器加载，托盘里看不到也照样锁着目录。重跑 `1-run.bat`，提示时按 `y`：脚本会先关掉资源管理器，挪完再自动重开。

**`[FAIL]` 说文件正在使用，又没列出是谁？**
多半是编辑器、Python/Jupyter 或终端开着里面的文件。打开资源监视器 → CPU → 关联的句柄，搜索文件夹名就能找到。

**挪完之后软件打不开了？**
先跑 `2-verify.bat` 看联接还在不在。还不行就跑 `9-undo.bat` 挪回原处。有反作弊或授权校验的软件（部分游戏、Office、Adobe），建议卸载后重新装到新位置。

**能删掉 D 盘根目录那些隐藏的文件夹吗？**
不能。它们是联接，软件靠它们找到新位置。**千万不要用 `Remove-Item -Recurse` 或清理工具删除联接**：PowerShell 会顺着联接把真实文件也删掉。要撤销就用 `9-undo.bat`。

**移动硬盘、U 盘能用吗？**
能挪文件（`plain`），但不能当联接的目标，拔掉就断了。exFAT、FAT32 格式的盘也建不了联接。

**跨盘迁移很慢？**
跨盘是真复制，大小取决于文件夹，复制完还要校验。同一个盘内挪动只是改名，几乎是瞬间完成。

## 文件

- `SKILL.md`：给 Agent 看的完整流程、目录模板和红线。
- `references/carry-away-checklist.md`：换电脑带走完整性清单。
- `references/compatibility.md`：盘的角色、跨盘迁移、哪些情况不能用联接、挪不动时怎么排查、内置的“别碰”名单。
- `scripts/`：迁移脚本、示例计划表和双击入口。
