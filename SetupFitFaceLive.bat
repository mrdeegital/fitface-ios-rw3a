@echo off
setlocal EnableExtensions
title FitFace Live - Setup & Verification Launcher
color 0E

set "PROJ_DIR=%~dp0"
if "%PROJ_DIR:~-1%"=="\" set "PROJ_DIR=%PROJ_DIR:~0,-1%"
set "VENV_PY=%PROJ_DIR%\.venv\Scripts\python.exe"
if not exist "%VENV_PY%" set "VENV_PY=python"

echo ============================================================================
echo   FitFace Live (Rebased on FitFace iOS) - Redmi Watch 3 Active
echo   Zero desktop map app · Zero PC dependency outdoors · Mi Fitness safe
echo ============================================================================
echo.

echo [1/2] Verifying FitFace Live iOS project, bundled watchfaces & safety gates...
"%VENV_PY%" "%PROJ_DIR%\FitFaceLive\scripts\verify_fitface_live.py"
if errorlevel 1 (
    echo.
    echo [ERROR] Verification failed. Review messages above.
    pause
    exit /b 1
)

echo.
echo [2/2] Choose what you want to do next:
echo   [1] Open Google Maps + Mi Fitness "Other" 60-Second iPhone Setup Guide (Zero App Install)
echo   [2] Publish FitFaceLive to GitHub Actions to build FitFace-Live.ipa for SideStore
echo   [3] Open SideStore Installation Guide
echo   [4] Exit
echo.
set /p "CHOICE=Enter 1, 2, 3, or 4: "

if "%CHOICE%"=="1" (
    start "" notepad "%PROJ_DIR%\GOOGLE_MAPS_WAZE_IOS_SETUP.md"
) else if "%CHOICE%"=="2" (
    powershell -ExecutionPolicy Bypass -File "%PROJ_DIR%\FitFaceLive\Publish-FitFaceLive.ps1"
    pause
) else if "%CHOICE%"=="3" (
    start "" notepad "%PROJ_DIR%\INSTALL_GUIDE.md"
)

endlocal
exit /b 0
