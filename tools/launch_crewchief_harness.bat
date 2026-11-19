@echo off
setlocal
cd /d "%~dp0\.."
echo Starting GT3 Crew Chief test harness server on http://localhost:8085 ...
start "" python -m http.server 8085
timeout /t 1 >nul
start http://localhost:8085/docs/mockups/apps_harness/crewchief.html
echo Harness launched. Close this window when done.
