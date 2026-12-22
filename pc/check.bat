@echo off
rem Kiem tra may tinh da san sang chua (Python, thu vien, board, Internet, giong doc).
cd /d "%~dp0"
if not exist ".venv\Scripts\python.exe" (
  echo [LOI] Chua cai dat. Hay chay install.bat truoc.
  pause & exit /b 1
)
".venv\Scripts\python.exe" bridge.py --check
pause
