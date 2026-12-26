@echo off
setlocal EnableExtensions EnableDelayedExpansion
title Modciv - Laptop Test Launcher

:: ============================================================================
:: Modciv Laptop Test Launcher (Windows)
:: Double-click anywhere to play or test Modciv on your Windows laptop!
:: - Auto-detects project folder (or downloads/clones Modciv if run standalone)
:: - Auto-detects Godot 4.4+ (or downloads official portable Godot 4.4.1)
:: - Test Laptop 16:9, Android Phone 20:9 Ultrawide, Fullscreen, Editor & Tests
::
:: Optional CLI shortcuts:
::   play_modciv.bat desktop      -> Launch 1280x720 windowed immediately
::   play_modciv.bat phone        -> Launch 1280x580 Android ultrawide preview
::   play_modciv.bat fullscreen   -> Launch native fullscreen immediately
::   play_modciv.bat editor       -> Open Modciv in the Godot 4 Editor
::   play_modciv.bat test         -> Run automated headless unit tests
::   play_modciv.bat update       -> Pull latest GitHub updates & re-import
:: ============================================================================

set "SCRIPT_DIR=%~dp0"
if "%SCRIPT_DIR:~-1%"=="\" set "SCRIPT_DIR=%SCRIPT_DIR:~0,-1%"

set "GODOT_VER=4.4.1-stable"
set "GODOT_URL=https://github.com/godotengine/godot/releases/download/%GODOT_VER%/Godot_v%GODOT_VER%_win64.exe.zip"
set "REPO_URL=https://github.com/The-SCI/modciv.git"
set "REPO_ZIP_URL=https://github.com/The-SCI/modciv/archive/refs/heads/main.zip"

:: 1. Locate Modciv project directory (current folder, .\modciv, or auto-fetch)
set "PROJECT_DIR="
if exist "%SCRIPT_DIR%\project.godot" (
    set "PROJECT_DIR=%SCRIPT_DIR%"
    goto :project_ready
)
if exist "%SCRIPT_DIR%\modciv\project.godot" (
    set "PROJECT_DIR=%SCRIPT_DIR%\modciv"
    goto :project_ready
)

echo.
echo [Modciv] project.godot not found next to this script.
echo [Modciv] Fetching latest Modciv repository into "%SCRIPT_DIR%\modciv" ...
where git >nul 2>nul
if !errorlevel! equ 0 (
    git clone "%REPO_URL%" "%SCRIPT_DIR%\modciv"
    if !errorlevel! neq 0 (
        echo [ERROR] git clone failed. Check your internet connection.
        pause
        exit /b 1
    )
) else (
    echo [Modciv] git not found - downloading source archive from GitHub...
    set "SRC_ZIP=%TEMP%\modciv_main.zip"
    curl.exe -fSL --progress-bar "%REPO_ZIP_URL%" -o "!SRC_ZIP!"
    if !errorlevel! neq 0 (
        echo [ERROR] Failed to download Modciv from GitHub.
        pause
        exit /b 1
    )
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Expand-Archive -LiteralPath $env:SRC_ZIP -DestinationPath $env:SCRIPT_DIR -Force"
    if exist "%SCRIPT_DIR%\modciv-main\project.godot" (
        move "%SCRIPT_DIR%\modciv-main" "%SCRIPT_DIR%\modciv" >nul
    )
    del /f /q "!SRC_ZIP!" >nul 2>nul
)
if not exist "%SCRIPT_DIR%\modciv\project.godot" (
    echo [ERROR] Could not locate project.godot after download.
    pause
    exit /b 1
)
set "PROJECT_DIR=%SCRIPT_DIR%\modciv"

:project_ready
set "TOOLS_DIR=%PROJECT_DIR%\.tools\godot4"

:: 2. Locate Godot 4.4+ executable (or download official portable Godot 4.4.1)
call :find_godot
if defined GODOT_EXE goto :godot_ready

echo.
echo [Modciv] Godot 4.4+ was not found on this laptop.
echo [Modciv] Downloading official portable Godot %GODOT_VER% [~66 MB] into:
echo          "%TOOLS_DIR%"
echo          No installation or administrator privileges required.
echo.
if not exist "%TOOLS_DIR%" mkdir "%TOOLS_DIR%"
set "GODOT_ZIP=%TOOLS_DIR%\godot_win64.zip"
curl.exe -fSL --progress-bar "%GODOT_URL%" -o "%GODOT_ZIP%"
if !errorlevel! neq 0 (
    echo.
    echo [ERROR] Failed to download Godot %GODOT_VER%.
    echo         You can manually download it from https://godotengine.org/download/windows/
    echo         and place Godot_v%GODOT_VER%_win64.exe inside "%TOOLS_DIR%".
    pause
    exit /b 1
)
echo [Modciv] Extracting Godot %GODOT_VER%...
powershell -NoProfile -ExecutionPolicy Bypass -Command "Expand-Archive -LiteralPath $env:GODOT_ZIP -DestinationPath $env:TOOLS_DIR -Force"
if !errorlevel! neq 0 (
    echo [ERROR] Failed to extract "%GODOT_ZIP%".
    pause
    exit /b 1
)
del /f /q "%GODOT_ZIP%" >nul 2>nul
call :find_godot
if not defined GODOT_EXE (
    echo [ERROR] Godot executable not found after extraction in "%TOOLS_DIR%".
    pause
    exit /b 1
)

:godot_ready

:: 3. Ensure Godot asset cache (.godot\imported) is imported on first launch
if not exist "%PROJECT_DIR%\.godot\imported" (
    echo.
    echo [Modciv] First-time setup: importing sprites, folio textures ^& audio...
    echo          This only happens once - about 10 to 20 seconds.
    "%GODOT_CONSOLE%" --headless --path "%PROJECT_DIR%" --import
    if !errorlevel! neq 0 (
        echo [WARN] Headless import returned code !errorlevel!; continuing to launch...
    )
)

:: 4. Support direct CLI arguments for instant launch
if /i "%~1"=="desktop"    goto :launch_desktop
if /i "%~1"=="phone"      goto :launch_phone
if /i "%~1"=="fullscreen" goto :launch_fullscreen
if /i "%~1"=="editor"     goto :launch_editor
if /i "%~1"=="test"       goto :run_tests
if /i "%~1"=="update"     goto :do_update

:: 5. Interactive Laptop Test Launcher Menu
:menu
cls
echo ============================================================================
echo   MODCIV - 4X Empire Strategy  [Laptop Test Launcher]
echo ============================================================================
echo   Project : %PROJECT_DIR%
echo   Engine  : %GODOT_EXE%
echo ----------------------------------------------------------------------------
echo.
echo   [1] Play - Laptop Windowed        (1280x720, 16:9)          [Default]
echo   [2] Play - Android Phone Preview  (1280x580, 20:9 Ultrawide)
echo   [3] Play - Fullscreen             (Native Laptop Resolution)
echo   [4] Open in Godot 4 Editor
echo   [5] Run Automated Headless Tests  (514 unit tests)
echo   [6] Pull Latest Updates from GitHub ^& Re-import Assets
echo   [Q] Quit
echo.
set "CHOICE="
set /p "CHOICE=Select option [1-6, Q] (Enter = 1): "
if "%CHOICE%"=="" set "CHOICE=1"
if /i "%CHOICE%"=="1" goto :launch_desktop
if /i "%CHOICE%"=="2" goto :launch_phone
if /i "%CHOICE%"=="3" goto :launch_fullscreen
if /i "%CHOICE%"=="4" goto :launch_editor
if /i "%CHOICE%"=="5" goto :run_tests
if /i "%CHOICE%"=="6" goto :do_update
if /i "%CHOICE%"=="q" exit /b 0
goto :menu

:launch_desktop
echo.
echo [Modciv] Launching Windowed 1280x720 (Mouse drag = pan, Wheel = zoom)...
start "" "%GODOT_EXE%" --path "%PROJECT_DIR%" --rendering-driver opengl3 --windowed --resolution 1280x720
exit /b 0

:launch_phone
echo.
echo [Modciv] Launching Android 20:9 Ultrawide Phone Preview (1280x580)...
start "" "%GODOT_EXE%" --path "%PROJECT_DIR%" --rendering-driver opengl3 --windowed --resolution 1280x580
exit /b 0

:launch_fullscreen
echo.
echo [Modciv] Launching Fullscreen...
start "" "%GODOT_EXE%" --path "%PROJECT_DIR%" --rendering-driver opengl3 --fullscreen
exit /b 0

:launch_editor
echo.
echo [Modciv] Opening project in Godot 4 Editor...
start "" "%GODOT_EXE%" --editor --path "%PROJECT_DIR%"
exit /b 0

:run_tests
echo.
echo [Modciv] Running automated headless test suite...
echo.
"%GODOT_CONSOLE%" --headless --path "%PROJECT_DIR%" --script res://tests/run_tests.gd
set "TEST_RC=!errorlevel!"
echo.
echo [Modciv] Test exit code: !TEST_RC!
pause
if "%~1"=="" goto :menu
exit /b !TEST_RC!

:do_update
echo.
where git >nul 2>nul
if !errorlevel! neq 0 (
    echo [ERROR] git is not installed on PATH. Cannot run git pull.
    pause
    goto :menu
)
if not exist "%PROJECT_DIR%\.git" (
    echo [ERROR] "%PROJECT_DIR%" is not a git clone. Re-clone with git to use auto-update.
    pause
    goto :menu
)
echo [Modciv] Pulling latest updates from origin/main...
git -C "%PROJECT_DIR%" pull --ff-only origin main
echo [Modciv] Re-importing project assets...
"%GODOT_CONSOLE%" --headless --path "%PROJECT_DIR%" --import
echo.
echo [Modciv] Update complete!
pause
if "%~1"=="" goto :menu
exit /b 0

:: ============================================================================
:: Helper: Locate Godot 4.4+ GUI & Console executables
:: ============================================================================
:find_godot
set "GODOT_EXE="
set "GODOT_CONSOLE="

:: 1. Explicit GODOT_BIN override
if defined GODOT_BIN if exist "%GODOT_BIN%" (
    set "GODOT_EXE=%GODOT_BIN%"
    goto :resolve_console
)

:: 2. Portable cached copy in .tools\godot4
if exist "%TOOLS_DIR%\Godot_v%GODOT_VER%_win64.exe" (
    set "GODOT_EXE=%TOOLS_DIR%\Godot_v%GODOT_VER%_win64.exe"
    goto :resolve_console
)
for %%F in ("%TOOLS_DIR%\Godot_v4.4*_win64.exe") do (
    if not defined GODOT_EXE set "GODOT_EXE=%%~fF"
)
if defined GODOT_EXE goto :resolve_console

:: 3. System PATH (verify Godot 4.4+ so an older Godot 3.x is skipped)
for %%N in (godot4.exe Godot_v4.4.1-stable_win64.exe godot.exe) do (
    if not defined GODOT_EXE (
        for /f "delims=" %%P in ('where %%N 2^>nul') do (
            if not defined GODOT_EXE (
                "%%~fP" --version 2>nul | findstr /b "4.4 4.5 4.6" >nul
                if !errorlevel! equ 0 set "GODOT_EXE=%%~fP"
            )
        )
    )
)
if defined GODOT_EXE goto :resolve_console

:: 4. Common Windows install & Downloads folders
call :scan_dir "%LOCALAPPDATA%\Programs\Godot"
call :scan_dir "%ProgramFiles%\Godot"
call :scan_dir "C:\Godot"
call :scan_dir "%USERPROFILE%\Downloads"
call :scan_dir "%USERPROFILE%\scoop\apps\godot\current"
call :scan_dir "%ProgramFiles(x86)%\Steam\steamapps\common\Godot Engine"

:resolve_console
if not defined GODOT_EXE exit /b 0
set "GODOT_CONSOLE=%GODOT_EXE%"
set "CANDIDATE_CONSOLE=%GODOT_EXE:.exe=_console.exe%"
if exist "%CANDIDATE_CONSOLE%" set "GODOT_CONSOLE=%CANDIDATE_CONSOLE%"
exit /b 0

:scan_dir
if defined GODOT_EXE exit /b 0
if not exist "%~1" exit /b 0
for %%F in ("%~1\Godot_v4.4*_win64.exe" "%~1\godot4*.exe") do (
    if not defined GODOT_EXE (
        echo %%~nxF | findstr /i "_console" >nul
        if !errorlevel! neq 0 set "GODOT_EXE=%%~fF"
    )
)
exit /b 0
