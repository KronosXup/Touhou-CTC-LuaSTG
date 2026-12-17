@echo off
setlocal
pushd "%~dp0" || exit /b 1
set "CTC_LANG=ja"
call Play.cmd
set "status=%errorlevel%"
popd
exit /b %status%
