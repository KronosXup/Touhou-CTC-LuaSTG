[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0)][string] $OriginalZip,
    [string] $OutputDir,
    [string] $ChineseZip,
    [string] $SccZip,
    [string] $Lettering,
    [string] $ZhHans,
    [string] $EngineZip,
    [string] $MesaDir,
    [string] $Sdl2Mingw,
    [ValidateSet("auto", "native", "evo")][string] $Audio = "auto"
)
$ErrorActionPreference = "Stop"
$python = $env:PYTHON
$pythonArgs = @()
if (-not $python) {
    if (Get-Command py.exe -ErrorAction SilentlyContinue) {
        $python = "py.exe"
        $pythonArgs += "-3"
    } else {
        $python = "python.exe"
    }
}
$pythonArgs += @("-B", "-X", "utf8", (Join-Path $PSScriptRoot "tools/build.py"),
    $OriginalZip, "--target", "windows", "--audio", $Audio)
if ($OutputDir)  { $pythonArgs += @("--output", $OutputDir) }
if ($ChineseZip) { $pythonArgs += @("--zh", $ChineseZip) }
if ($SccZip)    { $pythonArgs += @("--scc", $SccZip) }
if ($Lettering)   { $pythonArgs += @("--lettering", $Lettering) }
if ($ZhHans)     { $pythonArgs += @("--zh-hans", $ZhHans) }
if ($EngineZip)  { $pythonArgs += @("--engine-zip", $EngineZip) }
if ($MesaDir)    { $pythonArgs += @("--mesa", $MesaDir) }
if ($Sdl2Mingw)  { $pythonArgs += @("--sdl2-mingw", $Sdl2Mingw) }
& $python @pythonArgs
exit $LASTEXITCODE
