# 兼容性与边界

## 盘的角色

| 角色 | 判断方法 | 能做什么 |
|---|---|---|
| 系统盘 | `$env:SystemDrive`，有 `Windows` 文件夹 | 盘点、出带走清单；用户文件夹走“属性 → 位置”；大软件可以跨盘挪到数据盘并留联接；不在根目录新建分类文件夹 |
| 数据盘 | NTFS、固定盘、没有 Windows | 完整套用目录模板，同盘迁移靠重命名 |
| 移动盘 | `DriveType=Removable`，或 exFAT/FAT32 | 只能 `plain`；不能当联接目标（拔掉就断）；适合放带走区的拷贝 |
| 网络盘、NAS | `\\` 开头或映射盘 | 脚本拒绝；用备份软件同步 |

## 迁移方式（脚本自动判断）

| 情况 | 做法 | 失败时 |
|---|---|---|
| 同一分区 | 重命名 | 什么都不变 |
| 跨分区 | 原地改名为 `.__moving` 探测占用 → robocopy `/XJ` → 比对文件数和字节数 → 删暂存 → 建联接 | 删除之前的任何一步失败都会恢复原样 |
| 文件夹里还套着联接或符号链接 | 跨分区时拒绝，要手动处理 | — |

## 不要用联接的情况

- **Windows 已知文件夹**（桌面、文档、下载等）：用“属性 → 位置”，Windows 会自己更新注册。
- **应用商店应用**（WindowsApps、WpSystem、`AppData\Local\Packages`）：在“设置 → 应用 → 移动”里挪。
- **自带“更改位置”的软件**：Steam 库文件夹、Epic、WeGame 的游戏迁移、微信和 QQ 的存储位置、剪映草稿路径、浏览器下载目录、npm/pip 缓存（环境变量）。
- **服务和驱动**：显卡、声卡驱动目录，杀毒软件，反作弊（Vanguard、ACE 等内核驱动）。
- **带完整性校验或授权绑定路径的软件**：Office、Visual Studio、Adobe 全家桶。卸载后重新装到新位置。
- **云同步文件夹**：一律不碰。

## 挪不动的常见原因

同分区迁移就是改名，只要目录里有任何文件被打开，改名就会失败；但失败时什么都不会变。预览阶段会扫描所有进程加载的 exe 和 dll，提前标出 `[WARN]`；真正失败时，脚本会写出占用者和错误码，并给出处理办法。

| 现象 | 原因 | 处理 |
|---|---|---|
| 占用者是 `explorer.exe`，或报“访问被拒绝”（错误码 5） | 目录里的 DLL 被资源管理器加载了：网盘、压缩软件、Git 的右键菜单扩展（`*ShellExt*.dll`），TranslucentTB 这类任务栏美化工具（`ExplorerHooks.dll`） | 先从托盘退出程序，再到任务管理器 → Windows 资源管理器 → 重新启动，然后重跑 |
| 报“另一个进程正在使用此文件”（错误码 32），没列出占用者 | 某个文件被打开：编辑器、Python/Jupyter（尤其是 `.venv` 里的解释器）、当前目录在里面的终端、Windows Search、杀毒软件 | 关掉这些程序。找不到是谁时，打开资源监视器 → CPU → 关联的句柄，搜索文件夹名。最后的手段：临时停止 Windows Search |
| 列出了具体进程 | 程序本身还在运行 | 关掉它，包括托盘图标和后台服务 |

带右键菜单扩展的软件，挪完（联接还在原路径）右键菜单照常工作；如果软件提供“更改安装位置”，优先用它。

脚本找到占用者时会询问是否关掉它们再重试（系统进程除外）。如果占用者是资源管理器，脚本会先结束它，趁这个空当挪走目录、建好联接，再把它启动回来。不能只“重启资源管理器”：它一启动就会重新加载右键菜单扩展，又把目录锁上。

## 别碰（脚本内置拒绝）

- 盘符根目录本身、`Windows`、`Boot`、`Recovery`、`System Volume Information`、`$Recycle.Bin`、`$WINDOWS.~BT/~WS`、`$WinREAgent`、`$SysReset`、`Config.Msi`、`MSOCache`、`PerfLogs`。
- `WindowsApps`、`WpSystem`、`ModifiableWindowsApps`、`Common Files`、名为 `Microsoft*` 的组件目录、`dotnet`、`Windows Kits`、`Windows Defender`、`WindowsPowerShell`、`PowerShell`、`NVIDIA*`/`AMD`/`Intel`/`Realtek` 驱动目录。
- `C:\Users` 本身、整个用户目录、Windows 已知文件夹、`AppData` 的 Local/Roaming/LocalLow 根目录、`AppData\*\Packages`、`AppData\*\Temp`、OneDrive 同步目录。
- 根目录里不能当文件夹挪的东西：`pagefile.sys`、`hiberfil.sys`、`swapfile.sys`、`DumpStack.log`。脚本只处理文件夹，不会碰它们。
- 一组同名、后缀各不相同、同一时刻生成的文件：安全软件放的防勒索诱饵。
- 来历不明的 `.dat`、`.ini`、`.db`，以及用户声明过不许碰的区域。

这份名单是按文件夹名精确匹配的。用户自己的文件夹如果恰好叫 `Windows`、`Microsoft`、`PowerShell` 等名字，也会被拒绝，这时手动挪。

## 系统盘的清理

- 用“设置 → 存储 → 清理建议”或磁盘清理（`cleanmgr`）。**不要手删** `WinSxS`、`Installer`、`SoftwareDistribution`。
- 可以安全清的：`%LOCALAPPDATA%\Temp`、`CrashDumps`，以及各工具自己的缓存命令（`npm cache clean`、`pip cache purge`）。
- 休眠文件和页面文件：在系统设置里调整，不要手动删除。
