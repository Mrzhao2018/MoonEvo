# Run after scripts/check.ps1 and node browser/build.cjs
param([string]$Out = 'out/MoonEvo-Windows-x64')
$ErrorActionPreference = 'Stop'
Push-Location (Join-Path $PSScriptRoot '..')
try {
  $dir = $Out
  if (Test-Path "$dir.zip") { throw "Archive already exists: $dir.zip" }
  New-Item -ItemType Directory -Path $dir | Out-Null
  New-Item -ItemType Directory -Path "$dir/examples" | Out-Null
  Copy-Item -LiteralPath '_build/native/release/build/cmd/moonevo.exe','out/MoonEvo-Studio.html','LICENSE','docs/portable.md' -Destination $dir
  Copy-Item -LiteralPath 'examples/pair.json','examples/reference.csv','examples/estimate.csv' -Destination "$dir/examples"
  Copy-Item -LiteralPath 'examples/tracks' -Destination "$dir/examples" -Recurse
  node browser/licenses.cjs $dir
  if ($LASTEXITCODE) { throw 'Missing or inconsistent third-party notices' }
  $version = & "$dir/moonevo.exe" --version
  if ($LASTEXITCODE -or !$version -or !(Select-String -SimpleMatch "version = ""$version""" moon.mod)) { throw 'Version mismatch' }
  if (!(Select-String -SimpleMatch "MoonEvo Studio · v$version" -LiteralPath "$dir/MoonEvo-Studio.html" -Quiet)) { throw 'Studio version mismatch' }
  $usage = & "$dir/moonevo.exe" --help
  if ($LASTEXITCODE -or !($usage -match '--no-samples')) { throw 'Missing help' }
  Compress-Archive -Path "$dir/*" -DestinationPath "$dir.zip"
  $test = Join-Path $env:TEMP ("MoonEvo test " + [guid]::NewGuid())
  Expand-Archive -LiteralPath "$dir.zip" -DestinationPath $test
  Push-Location $test
  try {
    foreach ($name in 'NOTICE','third_party/moonbitlang-core/LICENSE','third_party/moonbitlang-core/NOTICE','third_party/moonbitlang-core/VERSION') {
      if (!(Test-Path -LiteralPath $name -PathType Leaf)) { throw "Missing $name in archive" }
    }
    & ./moonevo.exe eval --config examples/pair.json --out run
    if ($LASTEXITCODE -or !(Test-Path run/samples.csv) -or !(Test-Path MoonEvo-Studio.html)) { throw 'Portable evaluation failed' }
    & ./moonevo.exe compare-tracks --config examples/tracks/job.json --out tracks
    if ($LASTEXITCODE -or !(Test-Path tracks/scores.csv)) { throw 'Portable track comparison failed' }
    $summary = Get-Content run/summary.json -Raw | ConvertFrom-Json
    if ($summary.version -ne $version) { throw 'Report version mismatch' }
  } finally { Pop-Location }
  Get-FileHash "$dir.zip"
} finally { Pop-Location }
