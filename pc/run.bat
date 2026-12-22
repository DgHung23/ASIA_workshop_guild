@echo off
rem Chay VoiceBridge. Co the them tuy chon, vi du:  run.bat --mute   hoac   run.bat --say "Hello"
cd /d "%~dp0"
if not exist ".venv\Scripts\python.exe" (
  echo [LOI] Chua cai dat. Hay chay install.bat truoc.
  pause & exit /b 1
)
".venv\Scripts\python.exe" bridge.py %*
if errorlevel 1 pause
