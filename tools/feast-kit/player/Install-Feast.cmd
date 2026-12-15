@echo off
rem Double-click to set up the Feast. Add -Restore to undo: Install-Feast.cmd -Restore
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-Feast.ps1" %*
pause
