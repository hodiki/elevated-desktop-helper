---
name: elevated-desktop-helper
description: 在 Windows 上需要操作高完整性或管理员窗口时使用：由用户双击启动提权桌面助手并批准一次 UAC，再通过 send.ps1 发送白名单指令。不要用普通 UIA 或中完整性发送输入去驱动这些窗口。
---

# 提权桌面助手（elevated-desktop-helper）

**当前版本：1.0.0**（2026-12-03, Asia/Shanghai）

这是一份**独立 skill**，只覆盖高完整性 / 管理员窗口的操作。常规中完整性桌面自动化仍走 `windows-desktop-automation`；需要操作管理员窗口时，再加载本 skill，不要用普通 UIA 或中完整性发送输入去碰这些窗口。

本仓库同时提供可安装的助手程序。文件是版本化的，安装到固定目录，不要每次临时生成可执行文件。

## 1. 硬性规则

1. **由用户启动，不要从工具进程提权。** 用户在资源管理器中双击 `bin\ElevatedDesktopHelper.exe` 或 `scripts\start-helper.cmd`，并亲自批准一次 UAC。禁止 `Start-Process -Verb RunAs`，禁止默认做成登录计划任务静默自启，禁止改 UAC 策略（包括 `ConsentPromptBehaviorAdmin=0` 或 `EnableLUA=0`），禁止自动点击安全桌面上的 UAC，禁止用 SYSTEM / Winlogon 注入或内核输入驱动去点 UAC。
2. **助手不在或未就绪就停手。** 先读 `%LOCALAPPDATA%\elevated-desktop-helper\status.json`（或 `scripts\send.ps1 status`）。`ready` 不为真、文件不在、或记录的 PID 已退出时，请用户启动助手，不要擅自提权。
3. **先核对脚本是否已被当前进程加载。** 助手进程的启动时间必须晚于 `src\helper\Helper.ps1` 的修改时间。先拷贝脚本，再请用户重启助手。
4. **只发送白名单指令：** `ping`、`status`、`launch`、`focus`、`click`、`type`、`stop`。不要让助手执行任意脚本、联网或改注册表。
5. **工具回报成功，不等于界面已经改掉。** 尤其是 `type -Mode sendinput`：可能回报发出了 N 个字符，目标文本却没有变化。日常输入默认使用 `wmchar`，并以目标文件、控件值或窗口内容为准。
6. **打字前必须确认前台窗口就是目标。** 用独立的 `GetForegroundWindow` 核对标题（测试窗口为 `ELEVATED-HELPER-TEST`）或进程 PID。前台不是目标时中止输入，不要把字打进用户正在用的窗口。
7. **不要对着被挡住的坐标点击。** 先 `focus`（会把窗口提到前面，必要时补一次 Alt），再对 `WindowFromPoint` 确实属于目标窗口的坐标点击。点击回报成功不代表点中了目标。
8. **同一时刻不要并行再跑另一套桌面控制器**去操作同一目标。不要关闭用户正在看的窗口；只关闭本次启动的测试窗口。不要编辑用户已有文档。
9. **`launch` 只启动已存在的 `.exe`，参数必须是数组**，并拒绝常见解释器（`cmd.exe`、`powershell.exe`、`pwsh.exe`、`wscript.exe` 等）。不要用助手去启动用户没要求的安装程序或游戏。
10. **窗口标题必须精确匹配。** `focus -Title` 按完整标题相等查找；找不到就失败，不要用模糊包含误点用户窗口。

## 2. 安装与启动

建议安装到用户目录下的固定路径，例如 `%USERPROFILE%\elevated-desktop-helper`。不要和其他旧副本混用。

```bat
git clone https://github.com/hodiki/elevated-desktop-helper.git
REM 可放到 %USERPROFILE%\elevated-desktop-helper
scripts\build-all.cmd
```

编译只需系统自带的 .NET Framework 4 `csc.exe`，普通权限即可。然后请用户双击 `scripts\start-helper.cmd` 或 `bin\ElevatedDesktopHelper.exe`，批准一次 UAC，并保持标题为「提权桌面助手」的窗口开着。

助手就绪时，窗口里应看到简短中文说明：这是用户自己启动的助手、请保持窗口开着、不要在这个窗口里打字、关闭窗口即退出，以及当前完整性与 PID。详细运行日志写在 `%LOCALAPPDATA%\elevated-desktop-helper\helper.log`，不会在窗口里刷屏。

若助手拒绝启动，窗口会用白话说明原因（例如未能以管理员高完整性运行，或受到「作业结束时终止」限制）。这时不要改用工具静默拉起。

## 3. 探测

每次操作前探测：

- `status.json` 存在，`ready` 为真，`product` 为 `elevated-desktop-helper`，`integrity` 为 `High`，`isAdmin` 为真
- `status.pid` 对应的进程仍在，启动时间晚于 `Helper.ps1` 的修改时间
- 读取 `status.json` 时若偶发找不到文件，应短暂重试；`send.ps1` 已包含重试，因为助手会用临时文件替换状态文件
- 常见现象：助手可能 `inJob=true` 且 `jobQuery=unqueried`。只有在确认 `KILL_ON_JOB_CLOSE` 时才应拒绝；不要因为「在某个 Job 里」就判失败。有的系统上 `explorer.exe` 本身也可能在 Job 里
- 中完整性工具往往读不到高完整性进程的命令行；改用父进程 PID、窗口标题、`status.json` 和助手日志观察

`send.ps1` 在助手未就绪时会失败退出。探测非就绪状态时，直接读 `status.json`，不要只依赖 `send.ps1 status`。

## 4. 操作与验收

```bat
scripts\send.ps1 ping
scripts\send.ps1 status
scripts\send.ps1 launch -Path "%USERPROFILE%\elevated-desktop-helper\bin\TestWindow.exe"
scripts\send.ps1 focus -Title "ELEVATED-HELPER-TEST"
scripts\send.ps1 click -X <x> -Y <y>
scripts\send.ps1 type -Text "unique-string"
scripts\send.ps1 type -Text "unique-string" -Mode wmchar
scripts\send.ps1 stop
```

- **launch：** 子进程的父进程应是助手；`send.ps1` 返回后进程应仍在。带 `requireAdministrator` 的测试程序（`TestElev.exe`）若由已提权的助手启动，应能继承权限、不再弹出第二次可感知的 UAC。
- **focus：** 返回中的 `foreground`、`raised`、`altPulse` 只是助手自己的报告。必须再用独立的 `GetForegroundWindow` 确认前台标题和 PID。当前台是其他全屏窗口时，先 `focus` 把目标提到前面，再考虑点击。
- **click：** 只点击未被挡住、且 `WindowFromPoint` 属于目标窗口的坐标。随后再次确认前台仍是目标。
- **type：** 默认 `wmchar`，把 `WM_CHAR` 发到当前焦点控件。`sendinput` 仅用于对照，不得当作已写入的证据。打字前确认前台；打字后读目标内容（测试窗口写 `%LOCALAPPDATA%\elevated-desktop-helper\test-window.txt`）。成功标准是其中出现本次唯一字符串，而不是 API 返回的字符数。
- **stop：** 只停止助手本身。不要杀掉用户窗口。

测试窗口标题为 `ELEVATED-HELPER-TEST` 与 `ELEVATED-HELPER-ELEV-TEST`，只用于验收。不要用用户已有文档做试验。

## 5. 观察通道

中完整性工具通常可以读：`status.json`、`helper.log`、进程列表与父 PID / 启动时间、窗口 hwnd / 标题 / 类名 / 矩形、`GetForegroundWindow`、`WindowFromPoint`，以及测试窗口写出的文本文件。这些足够做验收。不要因为读不到高完整性进程的部分 CIM 字段，就改用更危险的方式去「看里面」。

## 6. 这不是常规桌面自动化的替代

本 skill 不替代 `windows-desktop-automation`、`desktop-gui-automation` 或 Windows-MCP。那些路线在中完整性下无法可靠驱动高完整性窗口（UIPI 会丢弃输入）。需要操作管理员窗口时，先完成本 skill 的探测，再用 `send.ps1`。

## 变更记录

- **1.0.0**（2026-12-03, Asia/Shanghai）：首次公开版本。显示名称是「提权桌面助手」；启动器为 `ElevatedDesktopHelper.exe`；状态目录为 `%LOCALAPPDATA%\elevated-desktop-helper`。启动窗口使用简短中文提示，运行日志只写文件。`focus` 在前台锁下会先把窗口提到前面，必要时补一次 Alt，并以独立前台查询验收。`type` 默认 `wmchar`；`sendinput` 在实测中出现过假成功，不得单独作为完成依据。`send.ps1` 读取 `status.json` 时会重试。`focus` 按窗口标题精确匹配。
