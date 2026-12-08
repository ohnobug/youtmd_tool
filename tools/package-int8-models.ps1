param([string]$InputDirectory='lib/ocr-quantization/int8')
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$inputRoot=Join-Path $root $InputDirectory
$report=Get-Content -LiteralPath (Join-Path $inputRoot 'quantization.json') -Raw | ConvertFrom-Json
$specPath=Join-Path $PSScriptRoot 'ocr-runtime.json'
$spec=Get-Content -LiteralPath $specPath -Raw | ConvertFrom-Json
if(!$spec.sourceModels){$spec | Add-Member sourceModels $spec.models}
foreach($model in $report.models){if((Get-FileHash -LiteralPath (Join-Path $inputRoot ('models/'+$model.name))).Hash -ne $model.sha256){throw ('Quantized model checksum failed: '+$model.name)}}
$archive=Join-Path $root 'components/ocr-int8-models.zip'
Copy-Item -LiteralPath (Join-Path $root 'runtime/ocr/PaddleOCR-RapidOCR-LICENSE.txt') -Destination $inputRoot -Force
Compress-Archive -Path (Join-Path $inputRoot 'models'),(Join-Path $inputRoot 'quantization.json'),(Join-Path $inputRoot 'PaddleOCR-RapidOCR-LICENSE.txt') -DestinationPath $archive -Force -CompressionLevel Optimal
$spec.models=@($report.models | ForEach-Object {[ordered]@{name=$_.name;sha256=$_.sha256}})
$spec | Add-Member -Force quantization ([ordered]@{mode=$report.mode;file='ocr-int8-models.zip';url='https://youtmd.com/downloads/ocr-int8-models-1.1.0.zip';sha256=(Get-FileHash -LiteralPath $archive).Hash.ToLowerInvariant();recipe='tools/quantize-ocr.py'})
[IO.File]::WriteAllText($specPath,($spec | ConvertTo-Json -Depth 9)+[Environment]::NewLine,[Text.UTF8Encoding]::new($false))
$runtime=Join-Path $root 'runtime/ocr'
foreach($model in $report.models){Copy-Item -LiteralPath (Join-Path $inputRoot ('models/'+$model.name)) -Destination (Join-Path $runtime ('models/'+$model.name)) -Force}
Copy-Item -LiteralPath (Join-Path $inputRoot 'quantization.json') -Destination $runtime -Force
$buildPath=Join-Path $runtime 'ocr-build.json'
$build=Get-Content -LiteralPath $buildPath -Raw | ConvertFrom-Json
$build | Add-Member -Force quantization $report.mode
$build.files=@(Get-ChildItem -LiteralPath $runtime -Recurse -File | Where-Object Name -ne 'ocr-build.json' | ForEach-Object {[ordered]@{path=$_.FullName.Substring($runtime.Length+1).Replace('\','/');sha256=(Get-FileHash -LiteralPath $_.FullName).Hash.ToLowerInvariant();bytes=$_.Length}})
$build | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $buildPath -Encoding utf8
Write-Output ('INT8 weights packaged: '+$archive)
