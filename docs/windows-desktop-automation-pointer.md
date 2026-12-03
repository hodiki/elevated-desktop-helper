# 写入 windows-desktop-automation 的按需调用说明（1.3.0 草稿）

建议在 `windows-desktop-automation` 升到 1.3.0 时加入。完整正文见同目录 `windows-desktop-automation-SKILL-1.3.0.md`，以及 README / 版本更新记录草稿。不要把 `elevated-desktop-helper` 的正文合并进那份路由 skill，也不要另列独立的中完整性 skill 或仓库。

## 组件表

将 `elevated-desktop-helper` 更新为 1.1.0，同一行覆盖两个启动器：中完整性启动器用于 Job 外常驻会话 / 前台锁 / 不得提权的普通窗口；提权启动器仅当目标窗口本身是高完整性或管理员时使用。不要用提权启动器去打普通中完整性窗口。

## 硬性规则

把原规则 12 扩展为完整性路由：

1. 默认走中完整性路线（本 skill / desktop-gui-automation，以及需要常驻会话时的 MediumDesktopHelper.exe）。
2. 仅当目标窗口本身是高完整性或管理员时，才使用 ElevatedDesktopHelper.exe。
3. 不要用提权启动器去打普通中完整性窗口（反作弊 / 安全策略可能拦截来自高完整性来源的合成输入）。
4. 若软件不分来源完整性一概拦截合成输入，两个启动器都无效。这不是权限问题。
5. 中完整性启动器不能驱动高完整性窗口（UIPI）。
6. 本 skill 不会自动调用或 `Start-Process` 任何启动器。同一时刻不要并行运行两个启动器或其他桌面控制器。

## 场景路由新增 / 修改

| 普通中完整性窗口，且需要工具 Job 之外的常驻会话 / 前台锁 | **elevated-desktop-helper 的中完整性启动器**（用户先启动，一般无 UAC；`send.ps1 -Target medium`） | 用提权启动器去打这些窗口；从工具进程里拉起助手 |
| 目标是高完整性或管理员窗口 | **elevated-desktop-helper 的提权启动器**（用户先启动并批准 UAC；`send.ps1 -Target elevated`） | 用 agent-desktop / UIA / 注入或中完整性启动器直接操作这些窗口；用提权启动器去打普通窗口 |

## 第 7 节

本 skill 不会在后台自动调用 `elevated-desktop-helper` 的任一启动器。遇到相应场景时，打开该 skill 并按其探测和验收步骤执行。
