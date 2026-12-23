# Run from the repository root in PowerShell 7, after a native release build.
param(
  [Parameter(Mandatory)][string]$Out,
  [string]$Exe = '_build/native/release/build/cmd/moonevo.exe',
  [string]$Generator = '_build/native/release/build/bench/bench.exe',
  [ValidateRange(4,1000000)][int]$Frames = 10000,
  [ValidateRange(1,100)][int]$Repeat = 3,
  [switch]$NoSamples
)
$ErrorActionPreference = 'Stop'
$exePath = (Resolve-Path -LiteralPath $Exe).Path
$root = (New-Item -ItemType Directory -Path $Out).FullName
$fixture = Join-Path $root 'input'
& $Generator --fixture $Frames $fixture
if ($LASTEXITCODE) { throw 'fixture generation failed' }
$records = foreach ($i in 1..$Repeat) {
  $dest = Join-Path $root "run-$i"
  $info = [Diagnostics.ProcessStartInfo]::new($exePath)
  $info.UseShellExecute = $false
  $info.CreateNoWindow = $true
  $info.RedirectStandardOutput = $true
  foreach ($arg in @('eval','--config',(Join-Path $fixture 'config.json'),'--out',$dest)) {
    $info.ArgumentList.Add($arg)
  }
  if ($NoSamples) { $info.ArgumentList.Add('--no-samples') }
  $timer = [Diagnostics.Stopwatch]::StartNew()
  $process = [Diagnostics.Process]::Start($info)
  $log = $process.StandardOutput.ReadToEndAsync()
  $peak = 0L
  try {
    do {
      $process.Refresh()
      if (!$process.HasExited) {
        $peak = [Math]::Max($peak,$process.PeakWorkingSet64)
      }
    } while (!$process.WaitForExit(10))
    $timer.Stop()
    if ($process.ExitCode) { throw $log.Result }
  } finally { $process.Dispose() }
  $samples = Join-Path $dest 'samples.csv'
  if ((Test-Path -LiteralPath $samples) -eq $NoSamples.IsPresent) { throw 'unexpected sample output' }
  $report = Get-Content -Raw -LiteralPath (Join-Path $dest 'summary.json') | ConvertFrom-Json -AsHashtable
  if ($report.frames -ne $Frames) { throw 'wrong evaluation length' }
  [pscustomobject]@{
    version = $report.version
    frames = $Frames
    run = $i
    elapsed_ms = $timer.ElapsedMilliseconds
    peak_bytes = $peak
    samples_bytes = if ($NoSamples) { 0 } else { (Get-Item -LiteralPath $samples).Length }
    raw_rmse_m = $report.metrics['raw:team'].rmse
  }
}
$records | Export-Csv -LiteralPath (Join-Path $root 'benchmark.csv')
$records | Format-Table
