---
name: windows-drive-organizer
description: 整理 Windows 上任意一块盘（系统盘 C:、数据盘、移动盘）：先查清换电脑必须带走的东西，再按“带走 / 安装版 / 绿色 / 游戏 / 软件数据 / 云同步 / 可清理 / 别碰”分类，个人数据集中到一个带走区，软件和游戏用隐藏目录联接（junction）归拢、不改注册表，可跨盘迁移，内置系统路径保护。Use when asked to organize or tidy any Windows drive, consolidate installed programs or games into one folder, move big apps off C:, or make sure nothing is lost before moving to a new PC.
---

# Windows 盘整理

整理完要做到两点：
1. 带走区里装着全部个人数据，换电脑只拷这一个文件夹（加上账号同步）。
2. 每块盘的根目录只剩几个用途固定的文件夹，软件照常能用。

C 盘和其他盘走同一套流程，区别只在系统保护和迁移方式。细节在两份参考文件里：
- `references/carry-away-checklist.md`：带走完整性清单。**每次都要过一遍**，C 盘和账号层是最容易漏的地方。
- `references/compatibility.md`：盘的角色、跨盘迁移、哪些不能用联接、内置的“别碰”名单。

## 目录模板（默认，按用户习惯调整）

| 位置 | 放什么 | 换电脑时 |
|---|---|---|
| 数据盘 `\_Files` | 所有个人数据和配置备份（带走区，**全机只有一个**） | **整个带走** |
| 各盘 `\Program Files`、`\Program Files (x86)` | 安装版软件 | 重新下载 |
| 数据盘 `\Portable` | 绿色软件 | 重新下载 |
| 数据盘 `\Games` | 游戏，以及启动器、对战平台、加速器 | 重新下载 |
| 各盘 `\ProgramData` | 软件的缓存和数据目录 | 不要 |
| 云同步文件夹 | OneDrive、网盘同步空间 | 原地不动，靠同步 |

系统盘不在根目录新建分类文件夹。系统盘上的个人文件，要么用“属性 → 位置”把已知文件夹整体指到数据盘，要么挪进带走区。

## 核心原则

1. **不改注册表。**软件挪走后，在原路径留一个隐藏的目录联接。批量替换注册表里的路径改不全，漏一处就是查不出来的故障。
2. **能用软件自己的“更改位置”就用。**比如 Steam 库、微信和 QQ 的存储位置、剪映草稿目录、已知文件夹的“位置”选项卡。用不了才用联接。
3. **数据库型的软件用它自己的导出功能**，不当普通文件夹拷（达芬奇、Lightroom、Zotero 等，见清单第 5 节）。
4. **认不出来的一律不动**，列出来问用户。安全优先于整齐。
5. **该用户拍板的都用提问工具问**（human-in-the-loop）：去向表、删除清单、要关掉的进程。只有拿到明确同意才执行，不要靠脚本里的交互提示。

## 流程

1. **带走清单（只读）。**按 `carry-away-checklist.md` 逐节检查。每项给出结论：拷进带走区 / 用软件导出 / 账号同步已覆盖。需要读系统盘用户目录时，先向用户要授权。
2. **盘点（只读）。**列出每块目标盘根目录、两个 Program Files 及可疑目录的前两层，不要对整盘跑 `du`（远程挂载会超时）。再确认盘的角色：用 `Get-Volume` 或 `fsutil fsinfo volumeinfo` 查文件系统和盘的类型。
   - 每一项归入八类：带走 / 安装版 / 绿色 / 游戏 / 软件数据 / 云同步 / 可清理 / 别碰。
   - 重点挖**藏在软件目录里的个人数据**：草稿、会话配置、代理节点、存档、项目里的 Agent 记忆目录（`.workbuddy`、`.claude`）。
   - 两个同名项目要对比，分清是源码、打包产物还是重复；代码仓库查有没有没推送的改动。
3. **出模板和去向表**，交给用户确认。把需要拍板的单独列出来：疑似残留、能重新拉取的源码克隆、空的软件库、跨盘的大目录（标出大小）。
4. **挪个人数据和绿色软件**（`plain`）。同一分区直接重命名；跨分区写进计划表，交给脚本处理。软件配置复制一份备份到带走区。
5. **清理。**只删用户确认过的东西。删空文件夹前先用 `ls -A` 确认真的空了。残留先看内容判断来源，再决定删不删。系统盘的清理按 `compatibility.md` 最后一节做。
   - **默认可恢复**：用 `scripts/quarantine.ps1` 把要删的东西挪进同盘的 `_to_delete\时间戳\`，并生成清单。用户检查过、亲手删掉这个文件夹，空间才会真正释放；在那之前用 `-Restore` 可以一键还原。不要直接 `Remove-Item`，也不要依赖回收站：东西太大时回收站可能直接永久删除。
   - **分两张清单问用户**：
     - **可再生**：虚拟环境（`.venv`）、`node_modules`、各种缓存、编译中间产物、能从远程重新拉的克隆。
     - **看着像垃圾、其实可能不可再生**：训练出来的模型权重（`*.pth`、`*.ckpt`、`*.safetensors`，尤其是用户自己训练的）、渲染好的成片和导出文件、游戏构建包、数据集、`.env` 和密钥、Agent 的记忆目录（`.workbuddy`、`.claude`、`.cursor`）、没有推送的仓库。这一类要逐项写明“删了以后要花多久、靠什么才能重新得到”，用户点头才能动。
6. **安装版、游戏、软件数据、跨盘迁移**：写进 `plan.csv`（出了问题也接着用同一份计划表重跑，已完成的会自动跳过，不要每轮另建新表），用 `scripts/organize.ps1` 跑。让用户先关掉相关程序，然后依次运行 `0-preview` → `1-run` → `2-verify`；撤销用 `9-undo`。预览会把被保护的路径和不满足条件的行标成 `[SKIP]` 并给出原因，被进程占用的标成 `[WARN]` 并写明谁在用。带右键菜单扩展或注入资源管理器的软件（网盘、压缩工具、任务栏美化），要先从托盘退出、重启资源管理器再跑。`FAIL` 的处理办法见 `compatibility.md` 的“挪不动的常见原因”。
7. **收尾。**
   - 更新引用旧路径的笔记、README 和索引。
   - 列出要用户手动做的事：重设开机自启、重建虚拟环境、在软件里改路径、停用授权。
   - 最后再对照带走清单确认一遍。

## Agent 直接调用脚本

Agent 自己能在 Windows 上执行 PowerShell 时，不用让用户双击 bat，直接这样调用：

```powershell
# 1. 预览：读输出里的 [SKIP] / [WARN]
& powershell -NoProfile -ExecutionPolicy Bypass -File <...>\organize.ps1 -Plan <plan.csv> -DryRun -NoPause
# 2. 执行：退出码 0 = 全部成功，1 = 有失败
& powershell -NoProfile -ExecutionPolicy Bypass -File <...>\organize.ps1 -Plan <plan.csv> -NoPause -NoElevate
# 3. 自检：退出码 0 = 全部 [ OK ]
& powershell -NoProfile -ExecutionPolicy Bypass -File <...>\organize.ps1 -Plan <plan.csv> -Verify -NoPause
```

- `-NoPause`：不等回车、不提问。遇到占用时只列出占用的进程，不会去关。
- `-NoElevate`：不另开管理员窗口，否则 Agent 看不到那个窗口的输出。权限不够的项会以 `[FAIL]` 报出来。
- **需要用户拍板的地方，用 Agent 自己的提问工具问**（human-in-the-loop，如 Claude 的 AskUserQuestion），不要指望脚本里的交互提示：
  1. 带 `-NoPause` 跑完后，从输出里收集每个 `[FAIL]` 下面的 `holders:` 进程列表。
  2. 用提问工具问用户：“这些进程占着某某目录，关掉它们再重试吗？没保存的内容会丢，资源管理器会自动重开。”
  3. 用户同意，才带 `-Yes` 重跑；不同意，就把这一项留给用户手动处理。
- **`-Yes` 会直接关掉占用进程**（包括资源管理器），没有用户的明确同意不能加。
- 挪系统盘 Program Files 下的东西需要管理员权限：要么 Agent 本身以管理员身份运行，要么让用户双击 `1-run.bat` 并确认 UAC。**Agent 不能替用户批准 UAC。**
- Agent 跑在沙盒或受限令牌里时（改名或删除返回错误码 5，看不到进程列表），脚本无能为力：如实告诉用户需要放开权限，或者改由用户双击运行。

## 红线

- **不要对联接用 `Remove-Item -Recurse`**：PowerShell 5.1 会顺着联接删掉真实文件。删联接用 `cmd /c rmdir`，删目录树用 `cmd /c rd /s /q`。
- **跨分区迁移必须“复制 → 校验 → 再删”**，robocopy 要带 `/XJ`。文件夹里套着联接的，不自动搬。
- **联接的目标只能是内置 NTFS 固定盘**；移动盘、exFAT、FAT32、网络盘上只能用 `plain`。
- **虚拟环境**（`.venv`、`uv_envs`）写死了绝对路径，挪完要重建。
- **联接不是备份。**带走区应该另外有一份拷贝或云同步。
- **含凭据的配置备份**（SSH、代理节点、`.env`）只能放进私有仓库或加密存放。
- **删除一律先进 `_to_delete`**，由用户自己清空。Agent 不直接做永久删除。

## scripts/

- `organize.ps1`：读取计划表（默认是同目录的 `plan.csv`，也可以用 `-Plan` 指定），列为 `Source,Target,Mode,Note`，`Mode` 取 `junction` 或 `plain`。
  - 同分区重命名；跨分区复制、比对文件数和字节数、再删除，任何一步失败都恢复原样。
  - 内置系统路径保护、NTFS 和固定盘检查、空间检查；`-DryRun`、`-Verify`、`-Undo`；幂等；每次运行写日志。
  - 脚本本身是纯 ASCII，计划表按 UTF-8 读取，可以放中文路径。
- `quarantine.ps1`：可恢复删除。把东西挪进同盘的 `_to_delete\时间戳\` 并写清单，`-Restore` 可以还原，`-NoPause` 供 Agent 调用。
- `plan.example.csv`：计划表示例。
- `0-preview.bat`、`1-run.bat`、`2-verify.bat`、`9-undo.bat`：双击运行的入口，需要时自动请求管理员权限。
- 无人值守参数：`-NoPause`、`-NoElevate`、`-Yes`，用法见上面“Agent 直接调用脚本”。

## 借鉴

- ComposioHQ/awesome-claude-skills · file-organizer：先出方案、确认后再执行、全程留日志。
- tamer1an · windows-disk-relocation：缓存走环境变量重定向，已知文件夹走 Windows 的“位置”选项卡。
- SethGammon/Citadel · houseclean、agensi · Disk Relocation：用联接迁移、robocopy `/XJ`、迁移后校验，认不出的不动。
- DenersonNobre/Cutler · windows-junction：联接是迁移不是备份；PowerShell 5.1 递归删除会顺着联接删掉真实文件。
