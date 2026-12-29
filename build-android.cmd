@echo off
setlocal
cd /d "%~dp0"
python tools\export_android.py %*
if errorlevel 1 exit /b 1
exit /b 0
