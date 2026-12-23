@echo off
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "outils\diagnostic.ps1"
pause
