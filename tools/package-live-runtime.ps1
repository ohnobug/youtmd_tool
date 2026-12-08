param([string]$Version='1.1.0')
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$specPath=Join-Path $PSScriptRoot 'live-runtime.json'
$spec=Get-Content -LiteralPath $specPath -Raw | ConvertFrom-Json
$source=Join-Path $root 'runtime/live'
if((Get-FileHash -LiteralPath (Join-Path $source 'srs.exe')).Hash -ne $spec.srs.exeSha256){throw 'Unexpected official SRS binary'}
$stage=Join-Path $root ('lib/srs-package/'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $stage,(Join-Path $root 'components') | Out-Null
Copy-Item -LiteralPath (Join-Path $source 'srs.exe'),(Join-Path $source 'SRS-LICENSE.txt') -Destination $stage
$archive=Join-Path $root 'components/live-runtime-windows-x64.zip'
Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $archive -CompressionLevel Optimal -Force
$spec.offline=[ordered]@{filename='live-runtime-windows-x64.zip';version=$Version;sha256=(Get-FileHash -LiteralPath $archive).Hash.ToLowerInvariant()}
$spec.PSObject.Properties.Remove('lighttpd')
$spec | ConvertTo-Json -Depth 7 | Set-Content -LiteralPath $specPath -Encoding utf8
Write-Output $archive
