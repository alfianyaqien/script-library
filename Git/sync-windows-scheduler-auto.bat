@echo off

:: ══════════════════════════════════════════════════════════════════════
:: Windows Task Scheduler: Automated Sync TSP → SHIPHATS
:: ══════════════════════════════════════════════════════════════════════
::
:: Creates a Windows Task Scheduler entry to run sync-auto-detect.sh
:: at a regular interval on the licensed laptop.
::
:: Usage:
::   sync-windows-scheduler-auto.bat install    - Create the scheduled task
::   sync-windows-scheduler-auto.bat uninstall  - Remove the scheduled task
::   sync-windows-scheduler-auto.bat status     - Check task status
::
:: Prerequisites:
::   - Git Bash installed (provides bash.exe)
::   - sync-auto-detect.sh in the same directory or configured path
::
:: ══════════════════════════════════════════════════════════════════════

set TASK_NAME=Sync-Auto-TSP-SHIPHATS-PROD
set SCRIPT_PATH=%~dp0sync-auto-detect.sh
set GIT_BASH="C:\Program Files\Git\bin\bash.exe"
set COMMAND_TO_RUN=%GIT_BASH% "%SCRIPT_PATH%" --cron
set INTERVAL=10
set FREQUENCY=MINUTE

set ACTION=%1
if "%ACTION%"=="" set ACTION=install

if /I "%ACTION%"=="install" goto :install
if /I "%ACTION%"=="uninstall" goto :uninstall
if /I "%ACTION%"=="status" goto :status
echo Unknown action: %ACTION%
echo Usage: %~nx0 [install^|uninstall^|status]
goto :eof

:: ── Install ──────────────────────────────────────────────────────────
:install
echo.
echo ══════════════════════════════════════════════════════
echo  Installing Scheduled Task: %TASK_NAME%
echo ══════════════════════════════════════════════════════
echo.
echo  Script    : %SCRIPT_PATH%
echo  Interval  : Every %INTERVAL% minutes
echo  Git Bash  : %GIT_BASH%
echo.

:: Verify Git Bash exists
if not exist %GIT_BASH% (
    echo ERROR: Git Bash not found at %GIT_BASH%
    echo Please install Git for Windows or update GIT_BASH path.
    goto :eof
)

:: Verify sync script exists
if not exist "%SCRIPT_PATH%" (
    echo ERROR: sync-auto-detect.sh not found at %SCRIPT_PATH%
    echo Please ensure the script is in the same directory as this .bat file.
    goto :eof
)

:: Create the scheduled task
schtasks /CREATE /TN "%TASK_NAME%" /TR "%COMMAND_TO_RUN%" /SC %FREQUENCY% /MO %INTERVAL% /F

if %ERRORLEVEL% EQU 0 (
    echo.
    echo Task "%TASK_NAME%" created successfully.
    echo It will run every %INTERVAL% minutes.
    echo.
    echo To run immediately:
    echo   schtasks /RUN /TN "%TASK_NAME%"
) else (
    echo.
    echo ERROR: Failed to create task. Try running as Administrator.
)
goto :eof

:: ── Uninstall ────────────────────────────────────────────────────────
:uninstall
echo.
echo Removing Scheduled Task: %TASK_NAME%
schtasks /DELETE /TN "%TASK_NAME%" /F

if %ERRORLEVEL% EQU 0 (
    echo Task "%TASK_NAME%" removed successfully.
) else (
    echo Task "%TASK_NAME%" not found or could not be removed.
)
goto :eof

:: ── Status ───────────────────────────────────────────────────────────
:status
echo.
echo ══════════════════════════════════════════════════════
echo  Task Status: %TASK_NAME%
echo ══════════════════════════════════════════════════════
echo.
schtasks /QUERY /TN "%TASK_NAME%" /V /FO LIST 2>nul

if %ERRORLEVEL% NEQ 0 (
    echo Task "%TASK_NAME%" is NOT installed.
    echo Run: %~nx0 install
)
goto :eof
