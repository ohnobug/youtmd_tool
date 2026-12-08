$ErrorActionPreference='Stop'
$projectRoot=Split-Path -Parent $PSScriptRoot
$base=Join-Path $projectRoot ('lib\srs-migration\installer-tests-'+[guid]::NewGuid().ToString('N'))
$archive=Join-Path $projectRoot 'components\live-runtime-windows-x64.zip'
$manifest=Get-Content -LiteralPath (Join-Path $projectRoot 'tools\live-runtime.json') -Raw | ConvertFrom-Json
$checks=0
function Check([bool]$Condition,[string]$Description) {
    if(!$Condition){throw $Description};$script:checks++;Write-Output ('PASS '+$Description)
}
function Fixture([string]$Name) {
    $root=Join-Path $base $Name
    New-Item -ItemType Directory -Force -Path (Join-Path $root 'tools'),(Join-Path $root 'components') | Out-Null
    Copy-Item -LiteralPath (Join-Path $projectRoot 'tools\setup-runtime.ps1'),(Join-Path $projectRoot 'tools\live-runtime.json') -Destination (Join-Path $root 'tools')
    Copy-Item -LiteralPath $archive -Destination (Join-Path $root 'components\live-runtime-windows-x64.zip')
    return $root
}
$valid=Fixture 'Chinese path 便携组件'
$installer=Join-Path $valid 'tools\setup-runtime.ps1'
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $installer -Component Live *> (Join-Path $base 'valid.log')
Check ($LASTEXITCODE -eq 0) 'offline component installation succeeds under Windows PowerShell'
Check ((Get-FileHash -LiteralPath (Join-Path $valid 'runtime\live\srs.exe')).Hash -eq $manifest.srs.exeSha256) 'installed SRS matches the pinned official binary'
Check (!(Test-Path -LiteralPath (Join-Path $valid 'runtime\live\lighttpd.exe'))) 'native HTTP needs no lighttpd executable'
Check ((Get-FileHash -LiteralPath (Join-Path $valid 'runtime\live\SRS-LICENSE.txt')).Hash -eq $manifest.srs.licenseSha256) 'SRS license is retained and verified'
Check (!(Test-Path -LiteralPath (Join-Path $valid 'runtime\live\mediamtx.exe'))) 'new installer does not extract the previous media server'
Check (!(Test-Path -LiteralPath (Join-Path $valid 'runtime\python'))) 'streaming installs without Python'
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $installer -Component Live *> (Join-Path $base 'repeat.log')
Check ($LASTEXITCODE -eq 0) 'repeating installation accepts intact components without downloading'
$lite=Fixture 'On-demand SRS with native HTTP'
Remove-Item -LiteralPath (Join-Path $lite 'components\live-runtime-windows-x64.zip')
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $lite 'tools\setup-runtime.ps1') -Component Live *> (Join-Path $base 'on-demand.log')
Check ($LASTEXITCODE -eq 0) 'lite install downloads official SRS without an external HTTP service'
Check ((Get-FileHash -LiteralPath (Join-Path $lite 'runtime\live\srs.exe')).Hash -eq $manifest.srs.exeSha256) 'on-demand download installs the exact pinned SRS executable'
Check (!(Test-Path -LiteralPath (Join-Path $lite 'runtime\python'))) 'on-demand streaming also needs no Python'
$bad=Fixture 'Corrupt offline archive'
$stream=[IO.File]::Open((Join-Path $bad 'components\live-runtime-windows-x64.zip'),[IO.FileMode]::Append)
try{$stream.WriteByte(0)}finally{$stream.Dispose()}
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $bad 'tools\setup-runtime.ps1') -Component Live *> (Join-Path $base 'rejected.log')
Check ($LASTEXITCODE -ne 0) 'modified component archive is rejected'
Check (!(Test-Path -LiteralPath (Join-Path $bad 'runtime\live\srs.exe'))) 'rejected archive installs no SRS executable'
Write-Output ('PASS '+$checks+' native SRS installer checks')
