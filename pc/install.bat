@echo off
rem Cai moi truong Python cho VoiceBridge (chi can chay 1 lan).
cd /d "%~dp0"
py -3.12 --version >nul 2>nul
if errorlevel 1 (
  echo [LOI] Chua cai Python 3.12. Xem README, muc 2.2.
  pause & exit /b 1
)
echo [1/3] Tao moi truong .venv ...
py -3.12 -m venv .venv
if errorlevel 1 ( echo [LOI] Khong tao duoc .venv & pause & exit /b 1 )
echo [2/3] Cai thu vien ...
".venv\Scripts\python.exe" -m pip install --upgrade pip
".venv\Scripts\python.exe" -m pip install -r requirements.txt
if errorlevel 1 ( echo [LOI] Cai thu vien that bai. Kiem tra Internet roi chay lai & pause & exit /b 1 )
echo [3/3] Kiem tra ...
".venv\Scripts\python.exe" bridge.py --check
pause
