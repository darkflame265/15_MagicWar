# User-run benchmark. Does NOT edit project.godot or export the game.
# Use -GodotExe for a local project run or -ExportExe for a real exported build.
param(
    [string]$GodotExe = "",
    [string]$ExportExe = "",
    [int[]]$Counts = @(200),
    [string[]]$Renderers = @("gl_compatibility","mobile","forward_plus"),
    [string[]]$Modes = @("baseline","engine2_world","engine3_full","engine4_planned","engine4_full","engine4_thread","baseline"),
    [ValidatePattern("^\d+x\d+$")][string]$Size = "2560x1440"
)
$ErrorActionPreference = "Stop"
$project = Split-Path -Parent $PSScriptRoot
if (($GodotExe -eq "") -eq ($ExportExe -eq "")) {
    throw "Specify exactly one of -GodotExe or -ExportExe."
}
$exe = if ($ExportExe) { $ExportExe } else { $GodotExe }
$exe = (Resolve-Path $exe).Path
$output = Join-Path $project "performance_reports"
New-Item -ItemType Directory -Force $output | Out-Null
$suite = (Get-Date -Format "yyyy-MM-ddTHH-mm-ss") + "_engine4_renderer_" + [guid]::NewGuid().ToString("N").Substring(0,8)
foreach ($renderer in $Renderers) {
    foreach ($count in $Counts) {
        foreach ($mode in $Modes) {
            $arguments = @()
            if ($GodotExe) { $arguments += @("--path", ('"' + $project + '"')) }
            $arguments += @("--rendering-method",$renderer,"--","--combat-profile=$count","--combat-profile-mode=$mode","--profile-suite=$suite","--profile-size=$Size","--uncapped","--replenish", ('"--profile-output=' + $output + '"'))
            Write-Host "RUN $renderer $count $mode"
            $process = Start-Process -FilePath $exe -ArgumentList $arguments -WorkingDirectory $project -Wait -PassThru
            if ($process.ExitCode -ne 0) { Write-Warning "FAILED $renderer $count $mode : $($process.ExitCode)" }
        }
    }
}
Write-Host "Reports: $output ; suite=$suite"
