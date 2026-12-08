# Run an already-exported Release exe; no changes to editor or project settings.
param(
    [Parameter(Mandatory=$true)][string]$Exe,
    [string[]]$Stages = @("duel","courtyard"),
    [int[]]$Counts = @(10,50,100),
    [string[]]$Modes = @("baseline","safe"),
    [int[]]$Caps = @(0),
    [int]$Seconds = 10,
    [switch]$FreezeRoster,
    [string]$Output = (Join-Path $PSScriptRoot "..\performance_reports")
)
$ErrorActionPreference = "Stop"
$Exe = (Resolve-Path $Exe).Path
$Output = [IO.Path]::GetFullPath($Output)
New-Item -ItemType Directory -Force $Output | Out-Null
$logs = Join-Path $env:TEMP ("MagicWar-campaign-logs-"+[guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory $logs | Out-Null
foreach($stage in $Stages) {
  foreach($count in $Counts) {
    foreach($mode in $Modes) {
      foreach($cap in $Caps) {
        $log = Join-Path $logs ("{0}_{1}_{2}_{3}.log" -f $stage,$count,$mode,$cap)
        $args = @("--fullscreen","--resolution","2560x1440","--rendering-method","gl_compatibility","--log-file",('"' + $log + '"'),"--","--campaign-profile=$stage","--campaign-count=$count","--campaign-mode=$mode","--campaign-seconds=$Seconds","--campaign-cap=$cap",('"--profile-output='+$Output+'"'))
        if ($FreezeRoster) { $args += "--campaign-freeze-roster" }
        $p = Start-Process -FilePath $Exe -WorkingDirectory (Split-Path $Exe) -ArgumentList $args -PassThru
        if(-not $p.WaitForExit(($Seconds+40)*1000)) {
            $p.Kill(); $p.WaitForExit()
            throw "Timeout $stage $count $mode $cap ($log)"
        }
        if($p.ExitCode -ne 0) { throw "Failed $stage $count $mode $cap ($log)" }
        Write-Output "Finished $stage $count $mode $cap : $log"
      }
    }
  }
}
