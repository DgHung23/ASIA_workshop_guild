@echo off
rem Sets VIVADO to the full path of vivado.bat. Override with:  set VIVADO_BAT=C:\path\to\vivado.bat
set "VIVADO="
if defined VIVADO_BAT if exist "%VIVADO_BAT%" set "VIVADO=%VIVADO_BAT%"
if not defined VIVADO (
  for %%R in ("C:\AMDDesignTools" "C:\Xilinx" "C:\Xilinx\Vivado" "C:\AMD" "D:\AMDDesignTools" "D:\Xilinx" "D:\Xilinx\Vivado") do (
    if exist "%%~R" for /d %%D in ("%%~R\*") do (
      if exist "%%D\Vivado\bin\vivado.bat" set "VIVADO=%%D\Vivado\bin\vivado.bat"
      if exist "%%D\bin\vivado.bat" set "VIVADO=%%D\bin\vivado.bat"
    )
  )
)
if not defined VIVADO (
  where vivado >nul 2>nul && set "VIVADO=vivado"
)
if not defined VIVADO (
  echo [LOI] Khong tim thay Vivado. Hay cai Vivado ^(xem README, muc 2.1^),
  echo       hoac dat duong dan:  set VIVADO_BAT=C:\duong\dan\vivado.bat
  exit /b 1
)
exit /b 0
