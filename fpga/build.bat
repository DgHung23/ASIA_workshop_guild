@echo off
cd /d "%~dp0"
call "%~dp0find_vivado.bat" || (pause & exit /b 1)
echo Dung Vivado: %VIVADO%
echo Dang build, mat vai phut...
if not exist build mkdir build
call "%VIVADO%" -mode batch -nojournal -log build\vivado.log -source build.tcl
if errorlevel 1 (
  echo [LOI] Build that bai. Xem file build\vivado.log
  pause & exit /b 1
)
echo [OK] Da tao bitstream\voicebridge_full.bit
pause
