param([string]$Out = ('out/run-' + (Get-Date -Format 'yyyyMMdd-HHmmss')), [switch]$Flight)
$ErrorActionPreference = 'Stop'
Push-Location (Join-Path $PSScriptRoot '..')
try {
  $windowsHost = [Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT
  if ($windowsHost) { . "$PSScriptRoot/env.ps1" }
  function Invoke-MoonEvoStep {
    param([string]$Program, [string[]]$Arguments)
    & $Program @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Program failed ($LASTEXITCODE)" }
  }
  Invoke-MoonEvoStep moon @('version','--all')
  Invoke-MoonEvoStep moon @('check','--target','native','--deny-warn')
  Invoke-MoonEvoStep moon @('test','--target','native')
  Invoke-MoonEvoStep moon @('build','--target','native','--release')
  $exe = '_build/native/release/build/cmd/cmd.exe'
  if ($windowsHost) {
    # The Windows packaging step expects the public executable name.
    $portable = '_build/native/release/build/cmd/moonevo.exe'
    Copy-Item -LiteralPath $exe -Destination $portable -Force
    $exe = $portable
  }
  Invoke-MoonEvoStep $exe @('demo','pair','--out',"$Out/pair")
  Invoke-MoonEvoStep $exe @('demo','timing','--out',"$Out/timing")
  Invoke-MoonEvoStep $exe @('demo','direction','--out',"$Out/direction")
  Invoke-MoonEvoStep $exe @('demo','tetra','--out',"$Out/tetra")
  Invoke-MoonEvoStep $exe @('eval','--config','examples/pair.json','--out',"$Out/custom")
  Invoke-MoonEvoStep $exe @('eval','--config','examples/pair.json','--out',"$Out/compact",'--no-samples')
  Invoke-MoonEvoStep $exe @('compare-tracks','--config','examples/tracks/job.json','--out',"$Out/tracks")
  if (Test-Path -LiteralPath "$Out/compact/samples.csv") { throw 'unexpected samples' }
  foreach ($file in 'summary.json','alignment.json','events.csv','overview.svg','report.md','metrics.tex') {
    if ((Get-FileHash -LiteralPath "$Out/custom/$file").Hash -ne (Get-FileHash -LiteralPath "$Out/compact/$file").Hash) {
      throw "compact mode mismatch in $file"
    }
  }
  if ($Flight) {
    if (!$env:MOONEVO_FLIGHT) { throw 'Set MOONEVO_FLIGHT to a local export directory' }
    Invoke-MoonEvoStep $exe @('flight','--data',$env:MOONEVO_FLIGHT,'--out',"$Out/flight")
  }
  Write-Output "Verified $exe -> $Out"
} finally { Pop-Location }
