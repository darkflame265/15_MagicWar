# Run explicitly from PowerShell. Builds a fresh release into a separate
# directory, then runs the existing benchmark script. Does not overwrite
# the normal build or change project.godot. Requires installed export templates.
param(
    [Parameter(Mandatory=$true)][string]$GodotExe,
    [int[]]$Counts = @(200),
    [string[]]$Renderers = @("gl_compatibility","mobile","forward_plus"),
    [string[]]$Modes = @("baseline","engine2_world","engine3_full","engine4_full","engine5_bridge_profile","engine5_core_serial","engine5_core_thread","baseline"),
    [ValidatePattern("^\d+x\d+$")][string]$Size = "2560x1440",
    [switch]$ExportOnly
)
$ErrorActionPreference = "Stop"
$project = Split-Path -Parent $PSScriptRoot
$exe = (Resolve-Path $GodotExe).Path
# Keep the exported package outside the source tree to avoid re-exporting it.
$dir = Join-Path $env:TEMP ("MagicWar-engine5-release-benchmark-" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory $dir | Out-Null
$export = Join-Path $dir "MagicWar.exe"
$arguments = @("--headless","--path",('"' + $project + '"'),"--export-release","Windows",('"' + $export + '"'))
$proc = Start-Process -FilePath $exe -ArgumentList $arguments -WorkingDirectory $project -Wait -PassThru
if ($proc.ExitCode -ne 0 -or -not (Test-Path $export)) { throw "Release export failed: $($proc.ExitCode). Check export templates." }
$native = Join-Path $dir "bullet_simulation.dll"
if (-not (Test-Path $native)) { throw "Release DLL missing: $native" }
$expected = (Get-FileHash (Join-Path $project "native\bullet_simulation.dll") -Algorithm SHA256).Hash
if ((Get-FileHash $native -Algorithm SHA256).Hash -ne $expected) { throw "Exported DLL differs from project DLL" }
Write-Host "Release export: $export"
Write-Host "Native SHA256: $expected"
if (-not $ExportOnly) {
    & (Join-Path $PSScriptRoot "benchmark_engine2.ps1") -ExportExe $export -Counts $Counts -Renderers $Renderers -Modes $Modes -Size $Size
}
