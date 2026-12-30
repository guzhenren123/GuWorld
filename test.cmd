@echo off
setlocal
cd /d "%~dp0"
set "G=.tools\bin\Godot_v4.8-stable_win64_console.exe"
if not exist "%G%" set "G=godot"
set "APPDATA=%CD%\.tools\testdata"
if not exist "%APPDATA%" mkdir "%APPDATA%"
set "LOG=%APPDATA%\test-%RANDOM%.log"
for %%S in (brotato gu_combat sword_gu save_resume heroes enemy_art depth_25d transitions hub_lobby dungeon_core dungeon_p0 dungeon_rules dungeon_journey refinement_transactions combat_regressions meta_transactions meta_progression android_mobile killer_weave killer_editor cultivation_ui expedition_ui) do (
  echo Testing %%S
  "%G%" --headless --path . --script res://tests/%%S.gd --quit-after 360 >"%LOG%" 2>&1
  if errorlevel 1 goto failed
  type "%LOG%"
  findstr /C:"ERROR:" "%LOG%" >nul && exit /b 1
  findstr /C:"failures=0" "%LOG%" >nul || exit /b 1
)
"%G%" --headless --path . --quit-after 10 -- --check-build >"%LOG%" 2>&1
if errorlevel 1 goto failed
type "%LOG%"
findstr /C:"ERROR:" "%LOG%" >nul && exit /b 1
if /I "%~1"=="--capture" (
  for %%S in (gu_combat sword_gu save_resume depth_25d dungeon_journey transitions cultivation_ui expedition_ui killer_editor) do (
    echo Testing rendered %%S captures
    if "%%S"=="transitions" (
      "%G%" --path . --script res://tests/%%S.gd -- --capture >"%LOG%" 2>&1
    ) else (
      "%G%" --path . --script res://tests/%%S.gd -- --capture --no-transitions >"%LOG%" 2>&1
    )
    if errorlevel 1 goto failed
    findstr /C:"ERROR:" "%LOG%" >nul && goto failed
    findstr /C:"failures=0" "%LOG%" >nul || goto failed
    type "%LOG%"
  )
)
echo All checks passed
exit /b 0
:failed
type "%LOG%"
exit /b 1
