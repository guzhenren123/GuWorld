@echo off
setlocal
cd /d "%~dp0"
set "G=.tools\bin\Godot_v4.8-stable_win64_console.exe"
if not exist "%G%" set "G=godot"
set "APPDATA=%CD%\.tools\testdata"
if not exist "%APPDATA%" mkdir "%APPDATA%"
set "LOG=%APPDATA%\test-%RANDOM%.log"
for %%S in (brotato save_resume heroes enemy_art cultivation_ui expedition_ui depth_25d transitions) do (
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
  for %%S in (save_resume cultivation_ui expedition_ui depth_25d transitions) do (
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
