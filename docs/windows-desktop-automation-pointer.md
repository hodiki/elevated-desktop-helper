# 写入 windows-desktop-automation 的按需调用说明（草稿）

建议在 `windows-desktop-automation` 升到 1.2.0 时加入，不把本助手的正文合并进那份路由 skill。

## 组件表新增一行

| [elevated-desktop-helper](https://github.com/hodiki/elevated-desktop-helper) 1.0.0 | 高完整性 / 管理员窗口：由用户启动提权桌面助手，再用 send.ps1 发白名单指令 | 本机 skill 或 GitHub |

## 硬性规则新增一条

**操作高完整性或管理员窗口时，不要用普通 UIA、中完整性发送输入或注入去驱动它们。** 先加载并遵循 `elevated-desktop-helper`：由用户双击启动助手并批准一次 UAC，工具只通过 `send.ps1` 发送白名单指令。助手不在就停手，不要从工具进程提权。

## 场景路由新增一行

| 目标是高完整性或管理员窗口 | **elevated-desktop-helper**（用户先启动提权桌面助手） | 用 agent-desktop / UIA / 注入直接操作这些窗口 |

## 第 7 节附近补一句

本 skill 不会在后台自动调用 `elevated-desktop-helper`。遇到管理员窗口时，打开那份 skill 并按其探测和验收步骤执行。
