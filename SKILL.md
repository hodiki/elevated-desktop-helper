---
name: elevated-desktop-helper
description: 在 Windows 上需要操作高完整性或管理员窗口，或需要一个不提权的中完整性常驻桌面助手时使用：由用户双击本仓库对应启动器（提权需批准一次 UAC；中完整性一般无 UAC），再通过 send.ps1 发送白名单指令。默认走中完整性路线；不要用提权启动器去操作普通中完整性窗口（尤其是带反作弊或安全策略的软件）。
---

# 提权桌面助手（elevated-desktop-helper）

**当前版本：1.1.0**（2026-12-03, Asia/Shanghai）

这是一份**独立 skill**，覆盖同一安装树里的两个启动器：

- **提权桌面助手**（`ElevatedDesktopHelper.exe`）：只用于高完整性 / 管理员窗口。
- **中完整性桌面助手**（`MediumDesktopHelper.exe`）：用于在工具进程的 Job Object 之外保持常驻会话、锁定前台，并操作不得提权的普通窗口。它补的是会话稳定性，不是新的权限能力。

常规中完整性桌面自动化仍走 `windows-desktop-automation` / `desktop-gui-automation`；只有需要这种常驻会话，或目标窗口本身是高完整性 / 管理员时，才加载本 skill。不要用普通 UIA 或中完整性发送输入去碰管理员窗口（UIPI 会丢弃输入），也不要用提权启动器去打普通窗口。

本仓库同时提供可安装的助手程序。文件是版本化的，安装到固定目录 `%USERPROFILE%\elevated-desktop-helper`，不要每次临时生成可执行文件。指令协议为 1.1。两个启动器共用 `src\helper\Helper.ps1` 与 `scripts\send.ps1`，靠启动参数 `-Mode`、`status.json` 的 `product` 字段和数据目录区分。

源码仓库：https://github.com/hodiki/elevated-desktop-helper

## 0. 怎么选路线

1. **默认走中完整性路线。** 先用现有的 `windows-desktop-automation` / `desktop-gui-automation`；需要在工具进程 Job Object 之外保持常驻会话、锁定前台，或目标明确不能提权时，再由用户启动本仓库的 `MediumDesktopHelper.exe`。
2. **只有目标窗口本身是高完整性或管理员时，才使用提权启动器** `ElevatedDesktopHelper.exe`。
3. **不要用提权启动器去操作普通中完整性窗口。** 尤其是带反作弊或安全策略的软件，可能拦截来自高完整性 / 已提权来源的全部合成输入，反而导致自动化失效。
4. **若软件不分来源完整性、一概拦截合成输入，两个启动器都无效。** 这不是权限问题，不要靠更换完整性级别来「打穿」这类保护。
5. **中完整性启动器不能驱动高完整性或管理员窗口（UIPI）。** 不要把它当成提权启动器的平级权限替代品。
6. **工具不得 `Start-Process` 任一启动器**，本 skill 也不会自动调用它们。由用户双击启动。同一时刻只运行其中一个启动器，也不要和其他桌面控制器并行。

## 1. 硬性规则

1. **由用户启动，不要从工具进程拉起或提权。** 提权：用户在资源管理器中双击 `bin\ElevatedDesktopHelper.exe` 或 `scripts\start-helper.cmd`，并亲自批准一次 UAC。中完整性：双击 `bin\MediumDesktopHelper.exe` 或 `scripts\start-medium.cmd`，一般不会出现 UAC；若出现，应取消并检查是否被设成「以管理员身份运行」。禁止 `Start-Process`（包括 `-Verb RunAs`），禁止默认做成登录计划任务静默自启，禁止改 UAC 策略（包括 `ConsentPromptBehaviorAdmin=0` 或 `EnableLUA=0`），禁止自动点击安全桌面上的 UAC，禁止用 SYSTEM / Winlogon 注入或内核输入驱动去点 UAC。
2. **助手不在或未就绪就停手。** 提权状态在 `%LOCALAPPDATA%\elevated-desktop-helper\status.json`（与 1.0.0 兼容）；中完整性状态在 `%LOCALAPPDATA%\elevated-desktop-helper\medium\status.json`。也可使用 `scripts\send.ps1 status`（加 `-Target elevated` 或 `-Target medium`，或省略以自动选择唯一就绪的助手）。`ready` 不为真、文件不在、或记录的 PID 已退出时，请用户启动对应启动器，不要擅自拉起。
3. **先核对脚本是否已被当前进程加载。** 助手进程的启动时间必须晚于 `src\helper\Helper.ps1` 的修改时间。先拷贝脚本，再请用户重启助手。
4. **只发送白名单指令：** `ping`、`status`、`launch`、`focus`、`click`、`type`、`stop`。不要让助手执行任意脚本、联网或改注册表。
5. **工具回报成功，不等于界面已经改掉。** 尤其是 `type -Mode sendinput`：C# `SendUnicodeText` 可能回报发出了 N 个字符，目标文本却没有变化。日常输入默认使用 `wmchar`（通过 `GetGUIThreadInfo` 把 `WM_CHAR` 发到当前焦点控件），并以目标文件、控件值或窗口内容为准。无效的 `type` 模式会回退到 `wmchar`。
6. **打字前必须确认前台窗口就是目标。** 用独立的 `GetForegroundWindow` 核对标题或进程 PID。提权测试窗口为 `ELEVATED-HELPER-TEST`；中完整性测试窗口为 `ELEVATED-HELPER-MEDIUM-TEST`。前台不是目标时中止输入，不要把字打进用户正在用的窗口，也不要打进助手自己的黑窗口。
7. **不要对着被挡住的坐标点击。** 先 `focus`（会把窗口临时置顶再取消置顶，并 `BringWindowToTop`，必要时补一次 Alt / VK 0x12），再对 `WindowFromPoint` 确实属于目标窗口的坐标点击。点击回报成功不代表点中了目标。不要在示例或脚本里写死个人机器上的坐标。
8. **同一时刻不要并行再跑另一套桌面控制器。** 尤其不要同时运行两个启动器，也不要和 agent-desktop、Windows-MCP 或注入脚本一起操作同一桌面。不要关闭用户正在看的窗口；只关闭本次启动的测试窗口。不要编辑用户已有文档。
9. **`launch` 只启动已存在的 `.exe`，参数必须是数组**，并拒绝常见解释器（`cmd.exe`、`powershell.exe`、`pwsh.exe`、`wscript.exe` 等）。不要用助手去启动用户没要求的安装程序或游戏。
10. **窗口标题必须精确匹配。** `focus -Title` 按完整标题相等查找，而不是包含匹配；找不到就失败，不要用模糊包含误点用户窗口。
11. **不要用提权启动器去操作普通中完整性窗口，也不要用中完整性启动器去操作高完整性或管理员窗口。** 见第 0 节。目标若只是普通窗口，即使自动化失败，也不要改用提权启动器「加把劲」。
12. **若目标不分来源完整性、一概拦截合成输入，两个启动器都无效。** 这不是权限不足。

## 2. 安装与启动

建议安装到用户目录下的固定路径，例如 `%USERPROFILE%\elevated-desktop-helper`。不要和其他旧副本混用。

```bat
git clone https://github.com/hodiki/elevated-desktop-helper.git
REM 可放到 %USERPROFILE%\elevated-desktop-helper
scripts\build-all.cmd
```

编译只需系统自带的 .NET Framework 4 `csc.exe`，普通权限即可，一次会生成两个启动器和全部测试窗口。

- 提权：请用户双击 `scripts\start-helper.cmd` 或 `bin\ElevatedDesktopHelper.exe`，批准一次 UAC，并保持标题为「提权桌面助手」的窗口开着。就绪时应看到：已就绪、管理员权限、完整性 High、进程 PID。
- 中完整性：请用户双击 `scripts\start-medium.cmd` 或 `bin\MediumDesktopHelper.exe`（一般不会出现 UAC），并保持标题为「中完整性桌面助手」的窗口开着。就绪时应看到：已就绪、非管理员、完整性 Medium、进程 PID。中完整性助手不得宣称自己具有管理员权限。

详细运行日志分别写在 `%LOCALAPPDATA%\elevated-desktop-helper\helper.log` 与 `%LOCALAPPDATA%\elevated-desktop-helper\medium\helper.log`，不会在窗口里刷屏。

若助手拒绝启动，窗口会用白话说明原因（例如未能以所需完整性运行，或受到「作业结束时终止」限制）。这时不要改用工具静默拉起，也不要为了「先跑起来」而用错启动器。

## 3. 探测

每次操作前探测对应启动器：

**提权**

- `status.json` 位于 `%LOCALAPPDATA%\elevated-desktop-helper\status.json`（路径与 1.0.0 兼容）
- `ready` 为真，`product` 为 `elevated-desktop-helper`，`integrity` 为 `High`，`isAdmin` 为真

**中完整性**

- `status.json` 位于 `%LOCALAPPDATA%\elevated-desktop-helper\medium\status.json`
- `ready` 为真，`product` 为 `elevated-desktop-helper-medium`，`integrity` 为 `Medium`（偶尔可能是 `MediumPlus`），`isAdmin` 为假
- 若 `integrity` 为 `High` / `System`，或 `isAdmin` 为真，视为启动方式错误：请用户关闭窗口，再以普通方式双击 `MediumDesktopHelper.exe`

**共用**

- `status.pid` 对应的进程仍在，启动时间晚于 `Helper.ps1` 的修改时间
- 读取 `status.json` 时若偶发找不到文件，应短暂重试；`send.ps1` 已包含重试，因为助手会用临时文件再 `Move-Item` 替换状态文件
- 常见现象：助手可能 `inJob=true` 且 `jobQuery=unqueried`。只有在确认 `KILL_ON_JOB_CLOSE` 时才应拒绝；不要因为「在某个 Job 里」就判失败。有的系统上 `explorer.exe` 本身也可能在 Job 里
- 中完整性工具往往读不到高完整性进程的命令行；改用父进程 PID、窗口标题、`status.json` 和助手日志观察
- `send.ps1` 默认 `-Target auto`：只有一个助手就绪时发给它；两个都就绪则失败（也不应同时运行）；都不就绪则失败并说明如何启动。要避免发错队列时，显式传入 `-Target elevated` 或 `-Target medium`
- `send.ps1` 在助手未就绪时会失败退出。探测非就绪状态时，也可直接读对应的 `status.json`

## 4. 操作与验收

```bat
scripts\send.ps1 ping -Target elevated
scripts\send.ps1 status -Target elevated
scripts\send.ps1 launch -Path "%USERPROFILE%\elevated-desktop-helper\bin\TestWindow.exe" -Target elevated
scripts\send.ps1 focus -Title "ELEVATED-HELPER-TEST" -Target elevated
scripts\send.ps1 click -X <x> -Y <y> -Target elevated
scripts\send.ps1 type -Text "unique-string" -Target elevated
scripts\send.ps1 type -Text "unique-string" -Mode wmchar -Target elevated
scripts\send.ps1 stop -Target elevated

scripts\send.ps1 launch -Path "%USERPROFILE%\elevated-desktop-helper\bin\TestMediumWindow.exe" -Target medium
scripts\send.ps1 focus -Title "ELEVATED-HELPER-MEDIUM-TEST" -Target medium
scripts\send.ps1 type -Text "unique-string" -Target medium
scripts\send.ps1 stop -Target medium
```

- **launch：** 子进程的父进程应是助手；`send.ps1` 返回后进程应仍在。带 `requireAdministrator` 的测试程序（`TestElev.exe`）若由已提权的助手启动，应能继承权限、不再弹出第二次可感知的 UAC。`TestMediumWindow.exe` 与 `TestMedium.exe` 清单均为 `asInvoker`，由中完整性助手启动时应保持中完整性、非管理员，且不应弹出 UAC。
- **focus：** 返回中的 `foreground`、`raised`、`altPulse` 只是助手自己的报告。必须再用独立的 `GetForegroundWindow` 确认前台标题和 PID。当前台是其他全屏窗口时，先 `focus` 把目标提到前面，再考虑点击。
- **click：** 只点击未被挡住、且 `WindowFromPoint` 属于目标窗口的坐标。随后再次确认前台仍是目标。
- **type：** 默认 `wmchar`，把 `WM_CHAR` 发到当前焦点控件。`sendinput` 仅用于对照，不得当作已写入的证据。打字前确认前台；打字后读目标内容。提权测试窗口写 `%LOCALAPPDATA%\elevated-desktop-helper\test-window.txt`；中完整性测试窗口写 `%LOCALAPPDATA%\elevated-desktop-helper\medium\test-window.txt`。成功标准是其中出现本次唯一字符串，而不是 API 返回的字符数。
- **stop：** 只停止当前目标助手本身。`scripts\stop-helper.cmd` 停止提权助手；`scripts\stop-medium.cmd` 停止中完整性助手。不要杀掉用户窗口。

测试窗口标题：

- 提权：`ELEVATED-HELPER-TEST`、`ELEVATED-HELPER-ELEV-TEST`
- 中完整性：`ELEVATED-HELPER-MEDIUM-TEST`、`ELEVATED-HELPER-MED-TEST`

只用于验收。测试输出写在对应数据目录下，不要写到用户文档目录。不要用用户已有文档做试验。

## 5. 观察通道

通常可以读：对应的 `status.json`、`helper.log`、进程列表与父 PID / 启动时间、窗口 hwnd / 标题 / 类名 / 矩形、`GetForegroundWindow`、`WindowFromPoint`，以及测试窗口写出的文本文件。中完整性助手的命令行通常也可读。这些足够做验收。不要因为读不到高完整性进程的部分 CIM 字段，就改用更危险的方式去「看里面」。

## 6. 这不是常规桌面自动化的替代

本 skill 不替代 `windows-desktop-automation`、`desktop-gui-automation` 或 Windows-MCP。那些中完整性路线无法可靠驱动高完整性窗口（UIPI 会丢弃输入）。需要操作管理员窗口时，先完成本 skill 中提权启动器的探测，再用 `send.ps1 -Target elevated`。普通窗口请走中完整性路线；需要常驻会话时，使用本仓库的中完整性启动器和 `send.ps1 -Target medium`。

## 变更记录

- **1.1.0**（2026-12-03, Asia/Shanghai）：在同一仓库和安装树中增加中完整性启动器 `MediumDesktopHelper.exe`（`asInvoker`，数据目录 `%LOCALAPPDATA%\elevated-desktop-helper\medium\`，`product` 为 `elevated-desktop-helper-medium`）。提权启动器的行为与 1.0.0 兼容，状态文件路径不变。共用协议 1.1 与 `Helper.ps1` / `send.ps1`；`send.ps1` 用 `-Target elevated|medium|auto` 选择队列。补充何时不要使用提权启动器：默认走中完整性路线；不要用提权启动器去打普通窗口，尤其是带反作弊或安全策略、可能拦截高完整性合成输入的软件。若软件不分来源完整性一概拦截合成输入，这不是权限问题。同一时刻不要运行两个启动器。工具不得拉起任一启动器。
- **1.0.0**（2026-12-03, Asia/Shanghai）：首次公开版本。显示名称是「提权桌面助手」；启动器为 `ElevatedDesktopHelper.exe`；状态目录为 `%LOCALAPPDATA%\elevated-desktop-helper`。启动窗口使用简短中文提示，运行日志只写文件。`focus` 在前台锁下会先把窗口提到前面，必要时补一次 Alt，并以独立前台查询验收。`type` 默认 `wmchar`；`sendinput` 在实测中出现过假成功，不得单独作为完成依据。`send.ps1` 读取 `status.json` 时会重试。`focus` 按窗口标题精确匹配。
