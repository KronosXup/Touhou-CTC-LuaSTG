@echo off
setlocal
pushd "%~dp0" || exit /b 1
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -NonInteractive -Command "$d=@(Get-CimInstance Win32_PnPEntity -Filter 'PNPClass=''Display'' AND ConfigManagerErrorCode=0' -OperationTimeoutSec 3 -ErrorAction Stop); if ($d.Count -eq 1 -and $d[0].Service -eq 'BasicDisplay') { exit 42 }" >nul 2>&1
if "%errorlevel%"=="42" (
    call Software.cmd
) else (
    "Touhou-CTC-Modern.exe"
)
set "status=%errorlevel%"
popd
exit /b %status%
