@echo off
setlocal
cd /d "%~dp0"
set "G=.tools\bin\Godot_v4.8-stable_win64.exe"
if not exist "%G%" set "G=godot"
"%G%" --path . --script res://tools/impact_preview.gd
