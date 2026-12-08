@echo off
rem Build for QNX 8.0. Default x86_64 (QEMU). Raspberry Pi 5: build.bat aarch64le
set ARCH=%1
if "%ARCH%"=="" set ARCH=x86_64
call "%USERPROFILE%\qnx800\qnxsdp-env.bat" >nul
set OUT=build\%ARCH%
if not exist %OUT% mkdir %OUT%
for %%P in (tools\hello gate\gate sensor\sensor_sim sensor\sensor_serial control\control tools\runas tools\cpuhog tools\probe tools\impostor) do (
  qcc -Vgcc_nto%ARCH% -Wall -O2 -o %OUT%\%%~nxP src\%%P.c || exit /b 1
)
qcc -Vgcc_nto%ARCH% -Wall -O2 -o %OUT%\typed src\tools\typed.c -lsecpol || exit /b 1
echo BUILD_OK %ARCH%
