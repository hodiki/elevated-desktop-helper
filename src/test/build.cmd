@echo off
setlocal
set ROOT=%~dp0..\..
set BIN=%ROOT%\bin
set CSC=%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe
if not exist "%CSC%" (
  echo csc.exe not found: %CSC%
  exit /b 1
)
if not exist "%BIN%" mkdir "%BIN%"
"%CSC%" /nologo /target:winexe /out:"%BIN%\TestWindow.exe" /r:System.Windows.Forms.dll /r:System.Drawing.dll "%~dp0TestWindow.cs"
if errorlevel 1 exit /b 1
"%CSC%" /nologo /target:winexe /out:"%BIN%\TestElev.exe" /r:System.Windows.Forms.dll /r:System.Drawing.dll /win32manifest:"%~dp0test-elev.manifest" "%~dp0TestElev.cs"
if errorlevel 1 exit /b 1
"%CSC%" /nologo /target:winexe /out:"%BIN%\TestMediumWindow.exe" /r:System.Windows.Forms.dll /r:System.Drawing.dll /win32manifest:"%~dp0test-medium-window.manifest" "%~dp0TestMediumWindow.cs"
if errorlevel 1 exit /b 1
"%CSC%" /nologo /target:winexe /out:"%BIN%\TestMedium.exe" /r:System.Windows.Forms.dll /r:System.Drawing.dll /win32manifest:"%~dp0test-medium.manifest" "%~dp0TestMedium.cs"
if errorlevel 1 exit /b 1
echo Built %BIN%\TestWindow.exe, TestElev.exe, TestMediumWindow.exe and TestMedium.exe
