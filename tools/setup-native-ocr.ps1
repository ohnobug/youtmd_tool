param([string]$ProjectRoot=(Split-Path -Parent $PSScriptRoot),[string]$CacheRoot='')
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.IO.Compression.FileSystem
$manifest=Get-Content -LiteralPath (Join-Path $PSScriptRoot 'ocr-runtime.json') -Raw | ConvertFrom-Json
$target=Join-Path $ProjectRoot 'runtime/ocr'
if(!$CacheRoot){$CacheRoot=Join-Path $env:TEMP ('youtmd-native-ocr-'+[guid]::NewGuid().ToString('N'))}
New-Item -ItemType Directory -Force -Path $target,$CacheRoot | Out-Null
function Valid([string]$Path,[string]$Hash){return (Test-Path -LiteralPath $Path -PathType Leaf) -and (!$Hash -or (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -eq $Hash)}
function Download([string]$Name,$Spec){
    $path=Join-Path $CacheRoot $Name
    if(!(Valid $path $Spec.sha256)){Invoke-WebRequest -Uri $Spec.url -OutFile $path -UseBasicParsing}
    if(!(Valid $path $Spec.sha256)){throw ('OCR archive checksum failed: '+$Name)}
    return $path
}
function ExtractOne([string]$Zip,[string]$Pattern,[string]$Destination,[string]$Hash=''){
    $archive=[IO.Compression.ZipFile]::OpenRead($Zip)
    try{
        $entry=@($archive.Entries | Where-Object {$_.FullName.Replace('\','/') -match $Pattern})
        if($entry.Count -ne 1){throw ('Missing or ambiguous OCR component: '+$Pattern)}
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Destination) | Out-Null
        $tmp=$Destination+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
        $read=$entry[0].Open();$write=[IO.File]::Create($tmp)
        try{$read.CopyTo($write)}finally{$read.Dispose();$write.Dispose()}
        if(!(Valid $tmp $Hash)){Remove-Item -LiteralPath $tmp;throw ('OCR file checksum failed: '+$Destination)}
        Move-Item -LiteralPath $tmp -Destination $Destination -Force
    }finally{$archive.Dispose()}
}
# The small bridge+CRT archive ships with every portable flavor. The large
# inference runtime and weights can be fetched on demand, without Python/pip.
$engine=Join-Path $ProjectRoot ('components/'+$manifest.engine.file)
if(!(Valid $engine $manifest.engine.sha256) -or !$manifest.engine.sha256){throw 'Native OCR engine archive missing or modified; extract the full application ZIP.'}
$engineList=[IO.Compression.ZipFile]::OpenRead($engine)
try{$files=@($engineList.Entries | Where-Object {$_.Name -and $_.FullName -notmatch '[\\/]' } | ForEach-Object {$_.Name})}finally{$engineList.Dispose()}
foreach($file in $files){ExtractOne $engine ('^'+[regex]::Escape($file)+'$') (Join-Path $target $file)}
if(!(Valid (Join-Path $target 'onnxruntime.dll') '4cb41e89b8bf30578e1dd95e9c40292d61974a4bfcd666409302c4f0c5aa8ce0') -or
   !(Valid (Join-Path $target 'onnxruntime_providers_shared.dll') '3b164f0019863266971843baca9551f015db7e502e2d9c4575f74c6a2bbbb78a') -or
   !(Test-Path -LiteralPath (Join-Path $target 'ONNXRuntime-ThirdPartyNotices.txt'))){
    # Verify the archive once, rather than trusting any system-installed ORT.
    $ort=Download 'onnxruntime-win-x64-1.20.1.zip' $manifest.onnxruntime
    foreach($name in @('onnxruntime.dll','onnxruntime_providers_shared.dll')){ExtractOne $ort ('/lib/'+[regex]::Escape($name)+'$') (Join-Path $target $name)}
    ExtractOne $ort '/LICENSE$' (Join-Path $target 'ONNXRuntime-LICENSE.txt')
    ExtractOne $ort '/ThirdPartyNotices.txt$' (Join-Path $target 'ONNXRuntime-ThirdPartyNotices.txt')
}
$missing=@($manifest.models | Where-Object {!(Valid (Join-Path $target ('models/'+$_.name)) $_.sha256)})
if($missing.Count){
  if($manifest.quantization){
    $weights=Join-Path $ProjectRoot ('components/'+$manifest.quantization.file)
    if(Test-Path -LiteralPath $weights){if(!(Valid $weights $manifest.quantization.sha256)){throw 'INT8 model archive checksum failed'}}
    else{$weights=Download 'ocr-int8-models.zip' $manifest.quantization}
    foreach($model in $missing){ExtractOne $weights ('^models/'+[regex]::Escape($model.name)+'$') (Join-Path $target ('models/'+$model.name)) $model.sha256}
    ExtractOne $weights '^quantization.json$' (Join-Path $target 'quantization.json')
  }else{
    $weights=Download 'rapidocr-models-1.4.4.whl' $manifest.modelsArchive
    foreach($model in $missing){ExtractOne $weights ('/models/'+[regex]::Escape($model.name)+'$') (Join-Path $target ('models/'+$model.name)) $model.sha256}
  }
}
$license=Join-Path $target 'PaddleOCR-RapidOCR-LICENSE.txt'
if(!(Valid $license $manifest.modelsLicense.sha256)){
    $source=Download 'RapidOCR-LICENSE' $manifest.modelsLicense
    Copy-Item -LiteralPath $source -Destination $license -Force
}
Write-Output ('Native PP-OCR ready (no Python): '+$target)
