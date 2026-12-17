@echo off
setlocal
pushd "%~dp0" || exit /b 1
set "CTC_SOFTWARE=1"
set "GALLIUM_DRIVER=llvmpipe"
set "LP_NUM_THREADS=4"
set "CTC_GPU_WAIT=0"
set "CTC_HZ=120"
"runtime\software\LuaSTG.exe"
set "status=%errorlevel%"
popd
exit /b %status%
