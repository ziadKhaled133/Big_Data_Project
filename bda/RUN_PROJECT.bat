@echo off
setlocal
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0run_all.ps1" %*
set EXITCODE=%ERRORLEVEL%
echo.
if %EXITCODE% neq 0 (
    echo The script failed with exit code %EXITCODE%.
) else (
    echo The script finished successfully.
)
echo.
pause
exit /b %EXITCODE%
