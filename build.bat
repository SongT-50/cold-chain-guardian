@echo off
rem Build for QNX 8.0 x86_64 (QEMU). For Raspberry Pi 5 use -Vgcc_ntoaarch64le.
call "%USERPROFILE%\qnx800\qnxsdp-env.bat" >nul
if not exist build mkdir build
qcc -Vgcc_ntox86_64 -Wall -O2 -o build\hello src\tools\hello.c || exit /b 1
qcc -Vgcc_ntox86_64 -Wall -O2 -o build\gate src\gate\gate.c || exit /b 1
echo BUILD_OK
