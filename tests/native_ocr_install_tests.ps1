$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$base=Join-Path $root ('lib/tests/native-ocr-installer-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path (Join-Path $base 'tools'),(Join-Path $base 'components') | Out-Null
Copy-Item -LiteralPath (Join-Path $root 'tools/setup-native-ocr.ps1'),(Join-Path $root 'tools/ocr-runtime.json') -Destination (Join-Path $base 'tools')
$archive=Join-Path $base 'components/ocr-native-engine-windows-x64.zip'
Copy-Item -LiteralPath (Join-Path $root 'components/ocr-native-engine-windows-x64.zip') -Destination $archive
if(Test-Path -LiteralPath (Join-Path $root 'components/ocr-int8-models.zip')){Copy-Item -LiteralPath (Join-Path $root 'components/ocr-int8-models.zip') -Destination (Join-Path $base 'components')}
$checks=0
function Check([bool]$OK,[string]$Message){if(!$OK){throw $Message};$script:checks++;Write-Output ('PASS '+$Message)}
$installer=Join-Path $base 'tools/setup-native-ocr.ps1'
$cache=Join-Path $root 'lib/native-ocr-deps'
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $installer -ProjectRoot $base -CacheRoot $cache *> (Join-Path $base 'install.log')
Check ($LASTEXITCODE -eq 0) 'Windows PowerShell installs native OCR without running Python'
$spec=Get-Content -LiteralPath (Join-Path $base 'tools/ocr-runtime.json') -Raw | ConvertFrom-Json
foreach($model in $spec.models){Check ((Get-FileHash -LiteralPath (Join-Path $base ('runtime/ocr/models/'+$model.name))).Hash -eq $model.sha256) ('original model hash matches '+$model.name)}
Check (!(Test-Path -LiteralPath (Join-Path $base 'runtime/python'))) 'no Python runtime directory is created'
Check (@(Get-ChildItem -LiteralPath (Join-Path $base 'runtime') -Recurse -File | Where-Object {$_.Extension -in @('.py','.pyc','.pyd') -or $_.Name -like 'python*'}).Count -eq 0) 'installed component has no Python interpreter or extension modules'
Check (Test-Path -LiteralPath (Join-Path $base 'runtime/ocr/PaddleOCR-RapidOCR-LICENSE.txt')) 'model and algorithm license is retained'
Check (@('msvcp140.dll','msvcp140_1.dll','vcruntime140.dll','vcruntime140_1.dll' | Where-Object {!(Test-Path -LiteralPath (Join-Path $base ('runtime/ocr/'+$_)))}).Count -eq 0) 'all app-local Visual C++ dependencies are included'
$modelPath=Join-Path $base ('runtime/ocr/models/'+$spec.models[0].name)
[IO.File]::WriteAllText($modelPath,'damaged')
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $installer -ProjectRoot $base -CacheRoot $cache *> (Join-Path $base 'repair.log')
Check ($LASTEXITCODE -eq 0) 'repair accepts intact components and replaces a damaged model'
Check ((Get-FileHash -LiteralPath $modelPath).Hash -eq $spec.models[0].sha256) 'repaired weight is byte-identical to the pinned original'
$stream=[IO.File]::Open($archive,[IO.FileMode]::Append);try{$stream.WriteByte(0)}finally{$stream.Dispose()}
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $installer -ProjectRoot $base -CacheRoot $cache *> (Join-Path $base 'rejected.log')
Check ($LASTEXITCODE -ne 0) 'modified native bridge archive is rejected'
$global:LASTEXITCODE=0
Write-Output ('PASS '+$checks+' native OCR installer checks')
