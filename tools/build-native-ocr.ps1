param([string]$CMake='cmake')
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$root=Split-Path -Parent $PSScriptRoot
$specPath=Join-Path $PSScriptRoot 'ocr-runtime.json'
$spec=Get-Content -LiteralPath $specPath -Raw | ConvertFrom-Json
$deps=Join-Path $root 'lib/native-ocr-deps'
$build=Join-Path $root 'lib/native-ocr-build'
$runtime=Join-Path $root 'runtime/ocr'
$engine=Join-Path $root 'lib/native-ocr-engine'
New-Item -ItemType Directory -Force -Path $deps,$build,$runtime,$engine,(Join-Path $root 'components') | Out-Null
function Dependency([string]$Name,$Source){
    $archive=Join-Path $deps ($Name+'.zip')
    if(!(Test-Path -LiteralPath $archive)){Invoke-WebRequest -Uri $Source.url -OutFile $archive -UseBasicParsing}
    if((Get-FileHash -LiteralPath $archive).Hash -ne $Source.sha256){throw ('Pinned dependency checksum failed: '+$Name)}
    $path=Join-Path $deps $Name
    if(!(Test-Path -LiteralPath $path)){Expand-Archive -LiteralPath $archive -DestinationPath $deps}
    return $path
}
$cv=Dependency ('opencv-'+$spec.opencv.version) $spec.opencv
$ort=Dependency ('onnxruntime-win-x64-'+$spec.onnxruntime.version) $spec.onnxruntime
& $CMake -S (Join-Path $root 'native/ocr') -B $build -G 'Visual Studio 17 2022' -A x64 "-DOCR_OPENCV_SOURCE=$cv" "-DOCR_ORT_INCLUDE=$ort/include"
if($LASTEXITCODE -ne 0){throw 'Native OCR configure failed'}
& $CMake --build $build --config Release --target YoutmdOCR --parallel 6
if($LASTEXITCODE -ne 0){throw 'Native OCR build failed'}
Copy-Item -LiteralPath (Join-Path $build 'Release/YoutmdOCR.dll') -Destination $engine -Force
Copy-Item -LiteralPath (Join-Path $cv 'LICENSE') -Destination (Join-Path $engine 'OpenCV-LICENSE.txt') -Force
Copy-Item -LiteralPath (Join-Path $cv '3rdparty/zlib/README') -Destination (Join-Path $engine 'zlib-README.txt') -Force
# SoftFloat's upstream notice is retained verbatim with its source excerpt.
Copy-Item -LiteralPath (Join-Path $cv 'modules/core/src/softfloat.cpp') -Destination (Join-Path $engine 'OpenCV-SoftFloat-source.txt') -Force
Copy-Item -LiteralPath (Join-Path $root 'native/ocr/NOTICE.md') -Destination (Join-Path $engine 'NATIVE-OCR-NOTICE.md') -Force
# ORT uses the Microsoft redistributable. App-local DLLs make the component
# portable even when no system-wide VC++ package has been installed.
$vswhere=Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
$vs=& $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
$crt=Get-ChildItem -Path (Join-Path $vs 'VC/Redist/MSVC/*/x64/Microsoft.VC143.CRT') -Directory | Sort-Object FullName -Descending | Select-Object -First 1
if(!$crt){throw 'Visual C++ x64 redistributables were not found'}
foreach($dll in @('msvcp140.dll','msvcp140_1.dll','vcruntime140.dll','vcruntime140_1.dll')){Copy-Item -LiteralPath (Join-Path $crt.FullName $dll) -Destination $engine -Force}
@'
Microsoft Visual C++ Redistributable for Visual Studio 2022
Copyright (c) Microsoft Corporation. All rights reserved.
Distributed as app-local DLLs under the Visual Studio 2022 REDIST terms:
https://learn.microsoft.com/visualstudio/releases/2022/redistribution
https://visualstudio.microsoft.com/license-terms/vs2022-ga-community/
Universal CRT is supplied by supported Windows 10/11 systems.
'@ | Set-Content -LiteralPath (Join-Path $engine 'Microsoft-VC-REDIST.txt') -Encoding utf8
$archive=Join-Path $root ('components/'+$spec.engine.file)
Compress-Archive -Path (Join-Path $engine '*') -DestinationPath $archive -Force -CompressionLevel Optimal
$spec.engine.sha256=(Get-FileHash -LiteralPath $archive).Hash.ToLowerInvariant()
[IO.File]::WriteAllText($specPath,($spec | ConvertTo-Json -Depth 8)+[Environment]::NewLine,[Text.UTF8Encoding]::new($false))
& (Join-Path $PSScriptRoot 'setup-native-ocr.ps1') -ProjectRoot $root -CacheRoot $deps
$files=@(Get-ChildItem -LiteralPath $runtime -Recurse -File | Where-Object Name -ne 'ocr-build.json' | ForEach-Object {
    [ordered]@{path=$_.FullName.Substring($runtime.Length+1).Replace('\','/');sha256=(Get-FileHash -LiteralPath $_.FullName).Hash.ToLowerInvariant();bytes=$_.Length}
})
[ordered]@{abi=1;architecture='x64';python=$false;opencvModules=@('core','imgproc');onnxruntime=$spec.onnxruntime.version;files=$files} |
    ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $runtime 'ocr-build.json') -Encoding utf8
$total=(Get-ChildItem -LiteralPath $runtime -Recurse -File | Measure-Object Length -Sum).Sum
Write-Output ('Native OCR ready: '+$runtime+' ('+$total+' bytes)')
