# 提权桌面助手（elevated-desktop-helper）

版本 1.1.0（2026-12-03）

由你启动一次对应的启动器，之后自动化工具通过文件队列发送白名单指令。同一安装树里有两个启动器：

- `ElevatedDesktopHelper.exe`：提权桌面助手（需点一次 UAC），用来操作高完整性或管理员窗口。
- `MediumDesktopHelper.exe`：中完整性桌面助手（一般不会出现 UAC），用来在工具进程的 Job Object 之外保持常驻会话，并协助操作普通（非管理员）窗口。它补的是会话稳定性，不是新的权限能力。

同一时刻只运行其中一个。工具进程不直接当长寿命进程的父进程，也不从工具调用里启动或提权。

显示名称分别是「提权桌面助手」和「中完整性桌面助手」，仓库和安装目录名是 `elevated-desktop-helper`。这是你自己的助手程序，不是系统组件，也不要把它伪装成系统进程。

完整操作步骤、安全边界和验收要求见 [SKILL.md](SKILL.md)。指令协议为 1.1。

源码仓库：https://github.com/hodiki/elevated-desktop-helper

```bat
git clone https://github.com/hodiki/elevated-desktop-helper.git
```

## 何时使用、何时不要使用

- 默认走中完整性路线：常规桌面自动化；需要常驻会话或目标明确不能提权时，再启动本仓库的中完整性启动器。
- **只有目标窗口本身是高完整性或管理员时，才使用提权启动器。**
- 不要用提权启动器去操作普通中完整性窗口。带反作弊或安全策略的软件，可能拦截来自高完整性来源的全部合成输入，反而导致自动化失效。
- 若软件不分来源完整性、一概拦截合成输入，两个启动器都无效。这不是权限问题。
- 中完整性启动器不能驱动高完整性或管理员窗口（UIPI）。
- 同一时刻不要同时运行两个启动器，也不要和其他桌面控制器一起运行。

## 四步用法

1. 先运行 `scripts\build-all.cmd` 编译两个启动器和测试窗口（只需系统自带的 `csc.exe`，普通权限即可）。然后在资源管理器中双击对应脚本或可执行文件：提权用 `scripts\start-helper.cmd` 或 `bin\ElevatedDesktopHelper.exe`（在 UAC 中选择「是」）；中完整性用 `scripts\start-medium.cmd` 或 `bin\MediumDesktopHelper.exe`（一般不会出现 UAC；若出现，请选择「否」）。不要从自动化工具进程里用 `Start-Process` 拉起，也不要做成登录计划任务静默自启。
2. 提权助手会检查自己是否为高完整性管理员；中完整性助手会检查自己是否为中完整性且非管理员。两者都只在确认存在 `KILL_ON_JOB_CLOSE` 时拒绝启动（普通 Job 可以继续运行）。请保持助手窗口开着，不要在那个黑窗口里打字。
3. 工具在干活前先读状态（或运行 `scripts\send.ps1 status`）。`send.ps1` 默认自动选择当前已就绪的那一个；也可显式传入 `-Target elevated` 或 `-Target medium`。还要核对助手进程的启动时间晚于 `Helper.ps1` 的修改时间。助手不在或未就绪就停手，请你启动，不要擅自拉起。
4. 只发送白名单指令：`ping`、`status`、`launch`、`focus`、`click`、`type`、`stop`。用完发送 `stop` 或直接关闭窗口。提权助手可用 `scripts\stop-helper.cmd`，中完整性助手可用 `scripts\stop-medium.cmd`。

建议安装到用户目录下的固定路径，例如 `%USERPROFILE%\elevated-desktop-helper`。不要和其他旧副本混用。

提权助手的状态文件仍在 `%LOCALAPPDATA%\elevated-desktop-helper\status.json`（与 1.0.0 兼容）。中完整性助手写在 `%LOCALAPPDATA%\elevated-desktop-helper\medium\`，以免互相覆盖。

## 发送指令

```bat
scripts\send.ps1 ping
scripts\send.ps1 status -Target elevated
scripts\send.ps1 launch -Path "%USERPROFILE%\elevated-desktop-helper\bin\TestWindow.exe" -Target elevated
scripts\send.ps1 focus -Title "ELEVATED-HELPER-TEST" -Target elevated
scripts\send.ps1 type -Text "hello" -Target elevated

scripts\send.ps1 status -Target medium
scripts\send.ps1 launch -Path "%USERPROFILE%\elevated-desktop-helper\bin\TestMediumWindow.exe" -Target medium
scripts\send.ps1 focus -Title "ELEVATED-HELPER-MEDIUM-TEST" -Target medium
scripts\send.ps1 type -Text "hello" -Target medium
scripts\send.ps1 stop -Target medium
```

省略 `-Target` 时，若只有一个助手就绪，会自动发给它；若两个都就绪，会失败并要求你指定目标（也不应同时运行两者）。

`type` 的默认模式是 `wmchar`。`sendinput` 可能回报成功但文字并未写入，不要只凭返回值判断。`launch` 只接受已存在的 `.exe` 路径，参数必须是数组，并拒绝常见解释器（如 `cmd.exe`、`powershell.exe`）。

## 安全边界

- 提权启动器每次由你点 UAC，不关 UAC，不做静默提权。中完整性启动器不请求管理员。
- 工具不得从自己的进程里拉起任一启动器。
- 点不了安全桌面上的授权弹窗。
- 助手不执行任意脚本、不联网、不改注册表。
- 带反作弊或独占全屏的程序仍可能拒绝合成输入；若拦截与来源完整性无关，换启动器也无效。
- 工具回报成功不等于界面已经改掉：`type` 和 `click` 之后必须读目标内容或确认前台窗口。
