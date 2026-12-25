@echo off
setlocal EnableExtensions DisableDelayedExpansion
chcp 65001 >nul 2>&1
set "PYTHONIOENCODING=utf-8"
set "PYTHONUTF8=1"
cd /d "%~dp0"
set "HERE=%~dp0"
set "GAME_DIR="
set "EXE_PATH="
set "PY="

echo.
echo ==================================================
echo   Pigeon Agents Chinese Patch - APPLY
echo ==================================================
echo.

py -3 -c "import sys" >nul 2>&1
if not errorlevel 1 set "PY=py -3"
if not defined PY (
  python -c "import sys" >nul 2>&1
  if not errorlevel 1 set "PY=python"
)
if not defined PY (
  python3 -c "import sys" >nul 2>&1
  if not errorlevel 1 set "PY=python3"
)
if not defined PY (
  echo [ERROR] Python 3 was not found.
  echo         Install Python 3 from https://www.python.org and enable "Add Python to PATH".
  goto :fail
)
echo [OK] Python: %PY%

%PY% -c "import capstone" >nul 2>&1
if errorlevel 1 (
  echo [INFO] Installing required module "capstone" ...
  %PY% -m pip install capstone --disable-pip-version-check >nul 2>&1
  %PY% -c "import capstone" >nul 2>&1
  if errorlevel 1 echo [WARN] capstone unavailable; short-label relocation may fail.
)

if not "%~1"=="" (
  call :resolve_arg "%~1"
) else (
  echo [INFO] Auto-detecting game directory ...
  call :autodetect
)

if not defined GAME_DIR if not defined EXE_PATH (
  echo.
  echo [INPUT] pigeon.exe was not found automatically.
  echo         Drag and drop the game folder ^("game"^) or pigeon.exe into this
  echo         window, or type the full path, then press Enter:
  set "USER_PATH="
  set /p "USER_PATH=> "
)
for /f "delims=" %%A in ("%USER_PATH%") do set "USER_PATH=%%~A"
if defined USER_PATH call :resolve_arg "%USER_PATH%"

if defined EXE_PATH (
  set "TARGET=%EXE_PATH%"
  set "BAK=%EXE_PATH%.orig_zh_bak"
) else if defined GAME_DIR (
  set "TARGET=%GAME_DIR%"
  set "BAK=%GAME_DIR%\pigeon.exe.orig_zh_bak"
) else (
  echo [ERROR] pigeon.exe not found.
  echo         Place this folder inside the game's "game" directory, or pass
  echo         the path of the game's "game" directory as an argument.
  goto :fail
)

echo [TARGET] %TARGET%

if defined EXE_PATH (
  %PY% "%HERE%patch.py" --exe "%EXE_PATH%"
) else (
  %PY% "%HERE%patch.py" --game-dir "%GAME_DIR%"
)
if errorlevel 1 goto :fail
echo.
echo [DONE] Patch applied. You can now launch the game from Steam.
pause
exit /b 0

:autodetect
rem Case 1: this script sits directly in the game dir (next to pigeon.exe)
if exist "%HERE%pigeon.exe" (
  set "GAME_DIR=%HERE%"
  exit /b 0
)
rem Case 2: this folder is inside the game's "game" dir (recommended)
if exist "%HERE%..\pigeon.exe" (
  for %%I in ("%HERE%..") do set "GAME_DIR=%%~fI"
  exit /b 0
)
rem Case 3: this folder is inside the game root (parent of "game")
if exist "%HERE%..\game\pigeon.exe" (
  for %%I in ("%HERE%..\game") do set "GAME_DIR=%%~fI"
  exit /b 0
)
rem Case 4: this folder is inside "steamapps\common\Pigeon Agents"
if exist "%HERE%..\..\game\pigeon.exe" (
  for %%I in ("%HERE%..\..\game") do set "GAME_DIR=%%~fI"
  exit /b 0
)
rem Case 5: common Steam library locations
for %%D in (
  "G:\SteamLibrary\steamapps\common\Pigeon Agents\game"
  "D:\SteamLibrary\steamapps\common\Pigeon Agents\game"
  "E:\SteamLibrary\steamapps\common\Pigeon Agents\game"
  "F:\SteamLibrary\steamapps\common\Pigeon Agents\game"
  "C:\Program Files (x86)\Steam\steamapps\common\Pigeon Agents\game"
  "C:\Program Files\Steam\steamapps\common\Pigeon Agents\game"
) do (
  if not defined GAME_DIR if exist "%%~D\pigeon.exe" set "GAME_DIR=%%~D"
)
exit /b 0

:resolve_arg
set "ARG="
for /f "delims=" %%A in ("%~1") do set "ARG=%%~A"
if not defined ARG exit /b 1
for %%F in ("%ARG%") do (
  if /i "%%~nxF"=="pigeon.exe" if exist "%%~F" set "EXE_PATH=%%~fF"
)
if defined EXE_PATH exit /b 0
if exist "%ARG%\pigeon.exe" (
  for %%I in ("%ARG%") do set "GAME_DIR=%%~fI"
  exit /b 0
)
if exist "%ARG%\game\pigeon.exe" (
  for %%I in ("%ARG%\game") do set "GAME_DIR=%%~fI"
  exit /b 0
)
exit /b 1

:fail
echo.
echo [ABORTED] No changes were made.
pause
exit /b 1
