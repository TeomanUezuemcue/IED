param([string]$RawDirectory = (Join-Path $PSScriptRoot 'data\raw'))

$ErrorActionPreference = 'Stop'
$pythonCommand = Get-Command python.exe -ErrorAction SilentlyContinue
$pythonExe = if ($pythonCommand) { $pythonCommand.Source } else {
    Join-Path $env:USERPROFILE '.cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe'
}
if (-not (Test-Path -LiteralPath $pythonExe)) { throw 'Install Python 3 with numpy and pandas, or set its location in this runner.' }

$rCommand = Get-Command Rscript.exe -ErrorAction SilentlyContinue
$rExe = if ($rCommand) { $rCommand.Source } else {
    Get-ChildItem -LiteralPath 'C:\Program Files\R' -Directory -ErrorAction SilentlyContinue |
        Sort-Object Name -Descending | ForEach-Object { Join-Path $_.FullName 'bin\Rscript.exe' } |
        Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
}
if (-not $rExe) { throw 'Install R or set Rscript.exe in this runner.' }

& $pythonExe (Join-Path $PSScriptRoot 'scripts\01_prepare_pnad.py') --raw $RawDirectory
if ($LASTEXITCODE -ne 0) { throw 'Data preparation failed. No new estimates have been produced.' }
& $rExe (Join-Path $PSScriptRoot 'scripts\02_estimate_older.R')
if ($LASTEXITCODE -ne 0) { throw 'Econometric estimation failed.' }
