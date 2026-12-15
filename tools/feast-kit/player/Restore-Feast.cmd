@echo off
rem Double-click to undo the Feast setup: restores the game data and unregisters the HUD.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-Feast.ps1" -Restore
pause
