@echo off
setlocal
set ROOT=%~dp0..\..
set OUT=%ROOT%\bin\ElevatedDesktopHelper.exe
set CSC=%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe
if not exist "%CSC%" (
  echo csc.exe not found: %CSC%
  exit /b 1
)
if not exist "%ROOT%\bin" mkdir "%ROOT%\bin"
"%CSC%" /nologo /target:exe /out:"%OUT%" /win32manifest:"%~dp0app.manifest" "%~dp0ElevatedDesktopHelper.cs"
if errorlevel 1 exit /b 1
echo Built %OUT%
