@echo off
rem Mo phong toan bo thiet ke bang Vivado xsim (khong can board). Ket qua cuoi phai la TEST PASSED.
cd /d "%~dp0"
call "%~dp0..\find_vivado.bat" || (pause & exit /b 1)
for %%I in ("%VIVADO%") do set "VBIN=%%~dpI"
if not exist work mkdir work
cd work
call "%VBIN%xvlog.bat" ..\..\src\uart_rx.v ..\..\src\uart_tx.v ..\..\src\i2s_mic.v ..\..\src\lcd_i2c.v ..\..\src\audio_out.v ..\..\src\top_full.v ..\tb_top_full.v || goto :fail
call "%VBIN%xelab.bat" tb_top_full -s tb || goto :fail
call "%VBIN%xsim.bat" tb -R > result.txt
type result.txt | findstr /C:"TEST PASSED" /C:"TEST FAILED" /C:"FAIL"
findstr /C:"TEST PASSED" result.txt >nul && (echo [OK] Mo phong dat & exit /b 0)
:fail
echo [LOI] Mo phong khong dat, xem sim\work\result.txt
exit /b 1
