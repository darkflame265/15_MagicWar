# Run an exported Release exe without a window by default.
# Use -Visible only for a presentation and GPU benchmark.
param(
    [Parameter(Mandatory=$true)][string]$Exe,
    [string[]]$Stages = @("duel","courtyard"),
    [int[]]$Counts = @(10,50,100),
    [string[]]$Modes = @("baseline","safe"),
    [int[]]$Caps = @(0),
    [int]$Seconds = 10,
    [switch]$FreezeRoster,
    [switch]$Headless,
    [switch]$Visible,
    [string]$Output = (Join-Path $PSScriptRoot "..\performance_reports")
)
$ErrorActionPreference = "Stop"
if ($Headless -and $Visible) { throw "Choose one of -Headless or -Visible." }
$background = -not $Visible
$Exe = (Resolve-Path $Exe).Path
$Output = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Output)
New-Item -ItemType Directory -Force $Output | Out-Null
$logs = Join-Path $env:TEMP ("MagicWar-campaign-logs-"+[guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory $logs | Out-Null
if ($background -and ($Caps.Count -ne 1 -or $Caps[0] -ne 0)) {
    throw "Pass cap 0 for headless CPU profiling. The runner applies its own fixed pacing."
}
foreach($stage in $Stages) {
  foreach($count in $Counts) {
    foreach($mode in $Modes) {
      foreach($cap in $Caps) {
        $log = Join-Path $logs ("{0}_{1}_{2}_{3}.log" -f $stage,$count,$mode,$cap)
        [string[]]$display = if ($background) { @("--headless") } else { @("--fullscreen","--resolution","2560x1440","--rendering-method","gl_compatibility") }
        $args = $display + @("--log-file",('"' + $log + '"'),"--","--campaign-profile=$stage","--campaign-count=$count","--campaign-mode=$mode","--campaign-seconds=$Seconds","--campaign-cap=$cap",('"--profile-output='+$Output+'"'))
        if ($background) { $args += "--campaign-headless" }
        if ($FreezeRoster) { $args += "--campaign-freeze-roster" }
        $window = if ($background) { "Hidden" } else { "Normal" }
        $p = Start-Process -FilePath $Exe -WorkingDirectory (Split-Path $Exe) -ArgumentList $args -WindowStyle $window -PassThru
        if(-not $p.WaitForExit(($Seconds+40)*1000)) {
            $p.Kill(); $p.WaitForExit()
            throw "Timeout $stage $count $mode $cap ($log)"
        }
        if($p.ExitCode -ne 0) { throw "Failed $stage $count $mode $cap ($log)" }
        if (-not (Test-Path -LiteralPath $log)) { throw "Missing benchmark log: $log" }
        if (Select-String -LiteralPath $log -Pattern "SCRIPT ERROR" -Quiet) {
            throw "Script error in $stage $count $mode $cap ($log)"
        }
        Write-Output "Finished $stage $count $mode $cap : $log"
      }
    }
  }
}
