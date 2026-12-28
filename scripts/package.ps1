# Run after scripts/check.ps1 and node browser/build.cjs
param(
  [string]$Out = 'out/MoonEvo-Windows-x64',
  [string]$Stage
)
$ErrorActionPreference = 'Stop'
Push-Location (Join-Path $PSScriptRoot '..')
try {
  $dir = $Out
  if (Test-Path "$dir.zip") { throw "Archive already exists: $dir.zip" }
  New-Item -ItemType Directory -Path $dir | Out-Null
  New-Item -ItemType Directory -Path "$dir/examples" | Out-Null
  Copy-Item -LiteralPath '_build/native/release/build/cmd/moonevo.exe','out/MoonEvo-Studio.html','LICENSE','docs/portable.md' -Destination $dir
  Copy-Item -LiteralPath 'examples/pair.json','examples/reference.csv','examples/estimate.csv' -Destination "$dir/examples"
  New-Item -ItemType Directory -Path "$dir/examples/tracks" | Out-Null
  foreach ($file in 'truth.tum','full.tum','partial.tum','job.json') {
    Copy-Item -LiteralPath "examples/tracks/$file" -Destination "$dir/examples/tracks"
  }
  node browser/licenses.cjs $dir
  if ($LASTEXITCODE) { throw 'Missing or inconsistent third-party notices' }
  $version = & "$dir/moonevo.exe" --version
  if ($LASTEXITCODE -or !$version -or !(Select-String -SimpleMatch "pub const VERSION = ""$version""" version.mbt)) { throw 'Version mismatch' }
  $usage = & "$dir/moonevo.exe" --help
  if ($LASTEXITCODE -or !($usage -match '--no-samples')) { throw 'Missing help' }
  Compress-Archive -Path "$dir/*" -DestinationPath "$dir.zip"
  $test = Join-Path $env:TEMP ("MoonEvo test " + [guid]::NewGuid())
  Expand-Archive -LiteralPath "$dir.zip" -DestinationPath $test
  node validation/portable.cjs $test $version
  if ($LASTEXITCODE) { throw 'Portable archive verification failed' }
  Push-Location $test
  try {
    & ./moonevo.exe eval --config examples/pair.json --out run
    if ($LASTEXITCODE -or !(Test-Path run/samples.csv) -or !(Test-Path MoonEvo-Studio.html)) { throw 'Portable evaluation failed' }
    & ./moonevo.exe compare-tracks --config examples/tracks/job.json --out tracks
    if ($LASTEXITCODE -or !(Test-Path tracks/scores.csv)) { throw 'Portable track comparison failed' }
    $summary = Get-Content run/summary.json -Raw | ConvertFrom-Json
    if ($summary.version -ne $version) { throw 'Report version mismatch' }
  } finally { Pop-Location }
  Get-FileHash "$dir.zip"
  # Stage the tested archive itself. Actions recompresses uploaded directories.
  if ($Stage) {
    New-Item -ItemType Directory -Path $Stage | Out-Null
    $archive = "MoonEvo-$version-Windows-x64.zip"
    Copy-Item -LiteralPath "$dir.zip" -Destination "$Stage/$archive"
    Copy-Item -LiteralPath "$dir/MoonEvo-Studio.html" -Destination $Stage
    $checksums = foreach ($name in $archive,'MoonEvo-Studio.html') {
      $hash = (Get-FileHash -LiteralPath "$Stage/$name" -Algorithm SHA256).Hash.ToLowerInvariant()
      "$hash  $name"
    }
    Set-Content -LiteralPath "$Stage/SHA256SUMS.txt" -Value $checksums -Encoding ascii
  }
} finally { Pop-Location }
