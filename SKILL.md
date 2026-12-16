---
name: windows-drive-organizer
description: 整理 Windows 数据盘（如 D 盘）：按“换电脑要带走 / 可重新下载的软件和游戏 / 软件数据 / 可清理 / 别碰”分类，个人数据集中到一个带走区，安装版软件用隐藏目录联接（junction）归拢、不改注册表。Use when asked to organize or tidy a Windows drive, consolidate scattered installed programs into Program Files, gather games or portable apps into one folder, or prepare a drive for moving to a new PC.
---

# Windows 数据盘整理

整理完的标准：根目录只剩几个用途固定的文件夹，其中一个是带走区，整个拷走就等于带走了全部个人数据。

## 默认目录模板（按用户习惯调整）

| 文件夹 | 放什么 | 换电脑时 |
|---|---|---|
| `X:\_Files` | 所有个人数据：文档、代码、素材、配置备份 | **整个带走** |
| `X:\Program Files`、`X:\Program Files (x86)` | 安装版软件 | 重新下载 |
| `X:\Portable` | 绿色软件（免安装） | 重新下载 |
| `X:\Games` | 游戏，以及只为游戏装的东西：启动器、对战平台、加速器 | 重新下载 |
| `X:\ProgramData` | 软件的缓存和数据目录 | 不要 |

## 核心原则

1. **不改注册表。**安装版软件挪走后，在原路径留一个目录联接并设为隐藏。注册表、快捷方式、开机自启、服务仍指向老路径，Windows 会自动转到新位置。批量替换注册表路径改不全，漏一处就是查不出来的隐性故障。
2. **能用软件自己的“更改位置”就用。**比如剪映的草稿路径、Steam 库文件夹、下载目录，优先在软件设置里改，不用联接。
3. **绿色软件和个人文件直接挪，不留联接。**挪完提醒用户重新设开机自启。
4. **认不出来的一律不动**，列出来问用户。

## 流程

1. **盘点（只读）。**列出根目录、两个 Program Files 及可疑目录的前两层。不要对整盘跑 `du`：远程挂载的 Windows 盘读得很慢，会超时。把每一项归入七类：带走 / 安装版 / 绿色 / 游戏 / 软件数据 / 可清理 / 别碰。
   - 重点挖**藏在软件目录里的个人数据**，例如剪映草稿（`JianyingPro Drafts`）、SSH 客户端会话配置、代理节点配置，以及项目里的 Agent 记忆目录（`.workbuddy`、`.claude` 等）。
   - 两个同名项目要先对比，分清是源码、打包产物还是真的重复。
2. **出模板和去向表**，交给用户确认。把需要用户拍板的单独列出来：疑似卸载残留、能从 GitHub 重新拉的源码克隆、空的 Obsidian 库这类东西。
3. **挪个人数据和绿色软件。**同一分区内直接 `mv`，本质是重命名，要么整个成功，要么什么都不动。失败一般是程序还开着，就跳过并记下来。软件配置要复制一份备份到带走区。
4. **清理。**只删用户确认过的东西。删空文件夹前先用 `ls -A` 确认真的空了。残留文件先看内容判断来源（比如 ini 里的更新地址），再决定删不删。
5. **安装版、游戏、软件数据。**写进 `plan.csv`，用 `scripts/organize.ps1` 迁移。用户关掉相关程序后，按顺序运行 `0-preview` → `1-run` → `2-verify`，需要撤销时运行 `9-undo`。
6. **收尾。**更新引用了旧路径的笔记、README 和索引。告诉用户还要手动做的事：重设开机自启、重建虚拟环境、在软件内改路径。

## 别碰

- `System Volume Information`、`$RECYCLE.BIN`。
- 根目录里同名、后缀各不相同、同一时刻生成的一组文件（如 `kF3m….doc/.pdf/.vmdk/.xls`）。这是安全软件放的防勒索诱饵文件，动了会触发报警。
- 来历不明的 `.dat`、`.ini`、`.db`。
- 用户声明过不许碰的冷数据区。

## 红线

- **不要对联接用 `Remove-Item -Recurse`。**PowerShell 5.1 会顺着联接把目标里的真实文件删掉。删联接只能用 `cmd /c rmdir <path>`，它只删链接本身。
- **只在同一分区内迁移。**跨分区要走这个顺序：复制 → 校验字节数和文件数 → 删源 → 建联接。robocopy 必须带 `/XJ`，否则会顺着已有联接复制，把已经搬走的东西又拷回来。
- **虚拟环境要重建。**`.venv`、`uv_envs` 里写死了绝对路径，挪完必须重建。
- **联接不是备份。**目标盘坏了，数据一样会丢。

## scripts/

- `organize.ps1`：读取同目录的 `plan.csv`，列为 `Source,Target,Mode,Note`，其中 `Mode` 取 `junction` 或 `plain`。
  - 支持 `-DryRun`（只预览）、`-Verify`（检查联接存在且指向正确）、`-Undo`（撤销）。
  - 幂等：已完成的项会自动跳过；单项建联接失败会自动挪回。
  - 每次运行在同目录写 `log-*.txt`。
  - 脚本本身是纯 ASCII，计划表用 UTF-8 读取，可以放中文路径。
- `plan.example.csv`：计划表示例。
- `0-preview.bat`、`1-run.bat`、`2-verify.bat`、`9-undo.bat`：双击运行的入口，需要时自动请求管理员权限。

## 借鉴

- ComposioHQ/awesome-claude-skills · file-organizer：先出方案、确认后再执行、全程留日志。
- tamer1an · windows-disk-relocation、SethGammon/Citadel · houseclean、agensi · Disk Relocation：用联接迁移、robocopy `/XJ`、迁移后校验联接指向。
