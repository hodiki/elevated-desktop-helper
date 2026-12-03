@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0send.ps1" stop -Target elevated
