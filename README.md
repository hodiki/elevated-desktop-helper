# 提权桌面助手（elevated-desktop-helper）

版本 1.0.0（2026-12-03）

由你启动一次（需点一次 UAC），之后自动化工具通过文件队列发送白名单指令，协助操作需要管理员权限的窗口。工具进程不直接当长寿命进程的父进程，也不从工具调用里提权。

显示名称是「提权桌面助手」，仓库和目录名是 `elevated-desktop-helper`，启动器是 `ElevatedDesktopHelper.exe`。这是你自己的助手程序，不是系统组件，也不要把它伪装成系统进程。

完整操作步骤、安全边界和验收要求见 [SKILL.md](SKILL.md)。

源码仓库：https://github.com/hodiki/elevated-desktop-helper

```bat
git clone https://github.com/hodiki/elevated-desktop-helper.git
```

## 四步用法

1. 先运行 `scripts\build-all.cmd` 编译启动器和测试窗口（只需系统自带的 `csc.exe`，普通权限即可）。然后在资源管理器中双击 `scripts\start-helper.cmd` 或 `bin\ElevatedDesktopHelper.exe`，在 UAC 中选择「是」。不要从自动化工具进程里用 `Start-Process -Verb RunAs` 拉起，也不要做成登录计划任务静默自启。
2. 助手会检查自己是否为高完整性管理员，并只在确认存在 `KILL_ON_JOB_CLOSE` 时拒绝启动（普通 Job 可以继续运行），然后写入 `%LOCALAPPDATA%\elevated-desktop-helper\status.json`。请保持助手窗口开着，不要在那个黑窗口里打字。
3. 工具在干活前先读这份状态（或运行 `scripts\send.ps1 status`）。还要核对助手进程的启动时间晚于 `Helper.ps1` 的修改时间，避免测到旧脚本。助手不在或未就绪就停手，请你启动，不要擅自提权。
4. 只发送白名单指令：`ping`、`status`、`launch`、`focus`、`click`、`type`、`stop`。用完发送 `stop` 或直接关闭窗口。

建议安装到用户目录下的固定路径，例如 `%USERPROFILE%\elevated-desktop-helper`。不要和其他旧副本混用。

## 发送指令

```bat
scripts\send.ps1 ping
scripts\send.ps1 status
scripts\send.ps1 launch -Path "%USERPROFILE%\elevated-desktop-helper\bin\TestWindow.exe"
scripts\send.ps1 focus -Title "ELEVATED-HELPER-TEST"
scripts\send.ps1 type -Text "hello"
scripts\send.ps1 type -Text "hello" -Mode wmchar
scripts\send.ps1 stop
```

`type` 的默认模式是 `wmchar`。`sendinput` 可能回报成功但文字并未写入，不要只凭返回值判断。`launch` 只接受已存在的 `.exe` 路径，参数必须是数组，并拒绝常见解释器（如 `cmd.exe`、`powershell.exe`）。

## 安全边界

- 每次由你点 UAC，不关 UAC，不做静默提权。
- 点不了安全桌面上的授权弹窗。
- 助手不执行任意脚本、不联网、不改注册表。
- 带反作弊或独占全屏的程序仍可能拒绝合成输入。
- 工具回报成功不等于界面已经改掉：`type` 和 `click` 之后必须读目标内容或确认前台窗口。
