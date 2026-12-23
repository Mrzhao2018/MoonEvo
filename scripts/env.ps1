$env:Path = "$HOME\.moon\bin;" + $env:Path
if (Test-Path "$PSScriptRoot/local-env.ps1") { . "$PSScriptRoot/local-env.ps1" }
if (-not (Get-Command cl.exe -ErrorAction SilentlyContinue)) {
  $finder = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
  $candidates = @($env:MOONEVO_VS)
  if (Test-Path $finder) {
    $candidates += & $finder -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
  }
  $vs = $candidates | Where-Object { $_ -and (Test-Path "$_\Common7\Tools\VsDevCmd.bat") } | Select-Object -First 1
  if (-not $vs) { throw 'Run in an x64 Visual Studio Developer PowerShell' }
  $lines = & cmd.exe /d /c ('call "' + $vs + '\Common7\Tools\VsDevCmd.bat" -no_logo -arch=x64 -host_arch=x64 && set')
  foreach ($line in $lines) {
    if ($line -match '^(PATH|INCLUDE|LIB|LIBPATH|WindowsSdkDir|VCToolsInstallDir|VCINSTALLDIR)=(.*)$') {
      [Environment]::SetEnvironmentVariable($Matches[1],$Matches[2],'Process')
    }
  }
}
if (-not (Get-Command cl.exe -ErrorAction SilentlyContinue)) { throw 'MSVC initialization failed' }
