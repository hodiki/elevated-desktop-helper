@echo off
setlocal
set ROOT=%~dp0..
set EXE=%ROOT%\bin\ElevatedDesktopHelper.exe
if not exist "%EXE%" (
  echo 未找到 ElevatedDesktopHelper.exe，请先运行 scripts\build-all.cmd。
  exit /b 1
)
echo 即将启动「提权桌面助手」。若出现 UAC，请选择「是」。
echo 请保持随后打开的助手窗口，不要在那个窗口里打字。
echo 不要与「中完整性桌面助手」同时运行，也不要从自动化工具进程里拉起。
start "" "%EXE%"
