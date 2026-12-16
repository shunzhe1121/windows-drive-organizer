# 带走完整性清单

整理任何一块盘之前，先逐项查一遍。每项给出三种结论之一：**拷进带走区** / **用软件自己导出** / **账号同步已覆盖（核实同步开着）**。找不到的项写“没用到”，不要跳过。

路径里的 `%USERPROFILE%` 一般是 `C:\Users\<用户名>`，`%APPDATA%` 是 `...\AppData\Roaming`，`%LOCALAPPDATA%` 是 `...\AppData\Local`。

## 1. 用户文件夹
- 桌面、文档、下载、图片、视频、音乐、收藏夹、Saved Games。先看“属性 → 位置”，确认它们是否已经被挪到别的盘。
- 文档里常藏着软件数据：`WeChat Files`、`Tencent Files`、`My Games`、各游戏的存档和录像、Office 模板。

## 2. 浏览器
- 书签、密码、扩展。先确认是否登录账号并开了同步；没开就导出书签（HTML），密码导出 CSV 或交给密码管理器。
- 配置目录：Chrome/Edge 在 `%LOCALAPPDATA%\Google\Chrome\User Data`、`%LOCALAPPDATA%\Microsoft\Edge\User Data`，Firefox 在 `%APPDATA%\Mozilla\Firefox\Profiles`。

## 3. 聊天记录
- 微信：设置 → 存储位置（默认在 `文档\WeChat Files` 或 `xwechat_files`），也可以用“迁移与备份”。
- QQ：设置 → 存储管理（默认在 `文档\Tencent Files`）。
- Telegram Desktop 的 `tdata` 只是登录态，换机重新登录即可。WhatsApp 走手机备份。

## 4. 邮件
- IMAP、Exchange：服务器上有，换机重新登录。
- **POP3 只存在本地**，必须带：Outlook 的 `.pst`（`文档\Outlook 文件`），Foxmail、网易邮箱大师的数据目录。

## 5. 自带数据库的软件（不能只拷文件，要用软件自己的导出或迁移功能）
- Zotero：数据目录默认在 `%USERPROFILE%\Zotero`（Edit → Settings → Advanced 可以看到）。整个目录带走，或用 Zotero 同步。
- DaVinci Resolve：项目存在数据库里。用 Project Manager 导出 `.drp`，或者备份整个数据库；另外记下素材所在路径。
- Lightroom：`.lrcat` 目录文件和预览文件，加上照片本身。
- 剪映、Premiere、PR 预设：草稿和工程目录，以及引用的素材路径。
- Obsidian 库、Calibre 书库、Anki（`%APPDATA%\Anki2`）、Notion 离线导出、本地 SQLite/MySQL/Postgres 的数据目录。

## 6. 开发环境
- 密钥和凭据：`%USERPROFILE%\.ssh`、`.gitconfig`、`.aws`、`.kube`、`.docker\config.json`、各 CLI 的 token、云盘 API key。**单独加密保存，不要推到公开仓库。**
- 代码：逐个仓库跑 `git status` 和 `git log @{u}..`，查有没有没推送的改动；被 gitignore 的 `.env`、本地数据、模型权重要单独带。
- WSL：`wsl --export <发行版> <文件>.tar`，新机器上用 `wsl --import`。
- Docker、Podman：命名卷和自建镜像要导出（`docker save`，卷用 tar 备份）。
- 虚拟机：VMware、VirtualBox、Hyper-V 的虚拟磁盘和配置。
- 编辑器和终端：VS Code（Settings Sync 或 `%APPDATA%\Code\User`）、JetBrains 设置、Windows Terminal 的 `settings.json`、PowerShell 的 `$PROFILE`。
- 系统层：用户和系统的环境变量（PATH）、`C:\Windows\System32\drivers\etc\hosts`、自建的计划任务。

## 7. 游戏
- 存档：`Saved Games`、`文档\My Games`、`%APPDATA%`、`%LOCALAPPDATA%`、`%USERPROFILE%\AppData\LocalLow`，以及游戏安装目录里的 save 文件夹。没有云存档的单机游戏、MOD 和自定义地图要带走。
- 录像和截图：游戏客户端设置里能看到路径。

## 8. 系统和杂项
- 手动安装的字体（`%LOCALAPPDATA%\Microsoft\Windows\Fonts`）、输入法自定义词库（导出）。
- 手机备份：iTunes/爱思助手的 `MobileSync\Backup`，各厂商的互传、备份目录。
- 软件授权：记下激活码。按机器绑定的（Adobe、JetBrains、Office、部分专业软件）**先在旧机上停用**。
- 两步验证和密码管理器：确认恢复码、主密码都在手上。
- 证书：个人证书、网银 U 盾驱动，按银行要求重装。

## 9. 云同步文件夹（不用拷，也不能挪）
- OneDrive、百度网盘同步空间、坚果云、Dropbox、iCloud。只要核实同步状态正常就行；挪动它们会触发重新同步，甚至被当成删除同步到云上。
