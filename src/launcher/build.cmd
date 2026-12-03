@echo off
setlocal
set ROOT=%~dp0..\..
set CSC=%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe
if not exist "%CSC%" (
  echo csc.exe not found: %CSC%
  exit /b 1
)
if not exist "%ROOT%\bin" mkdir "%ROOT%\bin"
"%CSC%" /nologo /target:exe /out:"%ROOT%\bin\ElevatedDesktopHelper.exe" /win32manifest:"%~dp0app.manifest" "%~dp0ElevatedDesktopHelper.cs"
if errorlevel 1 exit /b 1
"%CSC%" /nologo /target:exe /out:"%ROOT%\bin\MediumDesktopHelper.exe" /win32manifest:"%~dp0medium.manifest" "%~dp0MediumDesktopHelper.cs"
if errorlevel 1 exit /b 1
echo Built %ROOT%\bin\ElevatedDesktopHelper.exe
echo Built %ROOT%\bin\MediumDesktopHelper.exe
