@echo off
rem  program.bat          nap bitstream vao Basys 3
rem  program.bat check    chi kiem tra Vivado co thay board khong
cd /d "%~dp0"
call "%~dp0find_vivado.bat" || (pause & exit /b 1)
echo Dung Vivado: %VIVADO%
if not exist build mkdir build
call "%VIVADO%" -mode batch -nojournal -log build\program.log -source program.tcl -tclargs %*
if errorlevel 1 (
  echo [LOI] Khong nap duoc. Xem build\program.log va muc "Loi thuong gap" trong README.
  pause & exit /b 1
)
echo [OK] Xong.
pause
