@echo off
setlocal
call "%~dp0..\src\launcher\build.cmd"
if errorlevel 1 exit /b 1
call "%~dp0..\src\test\build.cmd"
if errorlevel 1 exit /b 1
echo Build finished.
