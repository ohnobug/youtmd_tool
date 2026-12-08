param([Parameter(Mandatory=$true)][string]$Directory,[string]$UPX='')
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$root=Split-Path -Parent $PSScriptRoot
$stage=[IO.Path]::GetFullPath($Directory)
if(!$stage.StartsWith(([IO.Path]::GetFullPath((Join-Path $root 'dist'))+'\'),[StringComparison]::OrdinalIgnoreCase)){throw 'UPX may only modify a staged distribution'}
$version='5.3.1'
$toolRoot=Join-Path $root 'lib/pack-tools'
New-Item -ItemType Directory -Force -Path $toolRoot | Out-Null
if(!$UPX){
 $zip=Join-Path $toolRoot "upx-$version-win64.zip"
 if(!(Test-Path -LiteralPath $zip)){Invoke-WebRequest "https://github.com/upx/upx/releases/download/v$version/upx-$version-win64.zip" -OutFile $zip -UseBasicParsing}
 if((Get-FileHash -LiteralPath $zip).Hash -ne '9ff51d1646153b33e8c595b02a4f042fe76be6e7f0abcb752918373ac1f9af04'){throw 'UPX archive checksum failed'}
 $UPX=Join-Path $toolRoot "upx-$version-win64/upx.exe"
 if(!(Test-Path -LiteralPath $UPX)){Expand-Archive -LiteralPath $zip -DestinationPath $toolRoot}
}
$script:records=[Collections.Generic.List[object]]::new()
function PackFile([string]$Path,[string]$Label){
 $before=(Get-Item -LiteralPath $Path).Length;$hash=(Get-FileHash -LiteralPath $Path).Hash
 $output=(& $UPX --best --lzma --compress-icons=0 --strip-relocs=0 $Path 2>&1 | Out-String)
 $code=$LASTEXITCODE
 if($code -eq 0){
   & $UPX -t $Path | Out-Null;if($LASTEXITCODE -ne 0){throw ('UPX integrity test failed: '+$Label)}
   $status='packed';$reason=''
 }else{
   if((Get-FileHash -LiteralPath $Path).Hash -ne $hash){throw ('Rejected file was modified: '+$Label)}
   if($output -notmatch 'GUARD_CF|not compressible|already packed|not supported|file is signed'){throw ('UPX failed: '+$Label+[Environment]::NewLine+$output)}
   $status='preserved';$reason=($output -split '\r?\n' | Where-Object {$_ -match 'Exception|not compressible|already packed|not supported|signed'} | Select-Object -Last 1).Trim()
 }
 $script:records.Add([ordered]@{file=$Label;status=$status;before=$before;after=(Get-Item -LiteralPath $Path).Length;sourceSHA256=$hash;sha256=(Get-FileHash -LiteralPath $Path).Hash;reason=$reason})
}
foreach($file in Get-ChildItem -LiteralPath $stage -Recurse -File | Where-Object Extension -in @('.exe','.dll')){PackFile $file.FullName $file.FullName.Substring($stage.Length+1)}
# The repair archive must install the same packed bridge as the full package.
$engine=Join-Path $stage 'components/ocr-native-engine-windows-x64.zip'
if(Test-Path -LiteralPath $engine){
 $nested=Join-Path $toolRoot ('engine-'+[guid]::NewGuid().ToString('N'));Expand-Archive -LiteralPath $engine -DestinationPath $nested
 foreach($file in Get-ChildItem -LiteralPath $nested -File | Where-Object Extension -in @('.exe','.dll')){PackFile $file.FullName ('components/ocr-engine/'+$file.Name)}
 Compress-Archive -Path (Join-Path $nested '*') -DestinationPath $engine -CompressionLevel Optimal -Force
 $path=Join-Path $stage 'tools/ocr-runtime.json';$spec=Get-Content -LiteralPath $path -Raw | ConvertFrom-Json;$spec.engine.sha256=(Get-FileHash -LiteralPath $engine).Hash.ToLowerInvariant();$spec | ConvertTo-Json -Depth 9 | Set-Content -LiteralPath $path -Encoding utf8
}
$ocr=Join-Path $stage 'runtime/ocr';$path=Join-Path $ocr 'ocr-build.json'
if(Test-Path -LiteralPath $path){
 $build=Get-Content -LiteralPath $path -Raw | ConvertFrom-Json;$build | Add-Member -Force packing 'UPX 5.3.1; CFG-enabled DLLs preserved'
 $build.files=@(Get-ChildItem -LiteralPath $ocr -Recurse -File | Where-Object Name -ne 'ocr-build.json' | ForEach-Object {[ordered]@{path=$_.FullName.Substring($ocr.Length+1).Replace('\','/');sha256=(Get-FileHash -LiteralPath $_.FullName).Hash.ToLowerInvariant();bytes=$_.Length}})
 $build | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $path -Encoding utf8
}
$srs=Join-Path $stage 'runtime/live/srs.exe'
if(Test-Path -LiteralPath $srs){$path=Join-Path $stage 'tools/live-runtime.json';$spec=Get-Content -LiteralPath $path -Raw | ConvertFrom-Json;$spec.srs | Add-Member -Force packedExeSha256 (Get-FileHash -LiteralPath $srs).Hash.ToLowerInvariant();$spec | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $path -Encoding utf8}
$qr=Join-Path $stage 'runtime/qr/quirc-build.json'
if(Test-Path -LiteralPath $qr){$build=Get-Content -LiteralPath $qr -Raw | ConvertFrom-Json;$build.dllSHA256=(Get-FileHash -LiteralPath (Join-Path $stage 'runtime/qr/QRCodeNative.dll')).Hash.ToLowerInvariant();$build.bytes=(Get-Item -LiteralPath (Join-Path $stage 'runtime/qr/QRCodeNative.dll')).Length;$build | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $qr -Encoding utf8}
Copy-Item -LiteralPath (Join-Path (Split-Path -Parent $UPX) 'LICENSE') -Destination (Join-Path $stage 'UPX-LICENSE.txt')
Copy-Item -LiteralPath (Join-Path (Split-Path -Parent $UPX) 'COPYING') -Destination (Join-Path $stage 'UPX-COPYING.txt')
[ordered]@{version=$version;force=$false;cfgPreserved=$true;files=@($script:records.ToArray())} | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $stage 'packing.json') -Encoding utf8
$global:LASTEXITCODE=0
Write-Output ('UPX staging complete: '+$stage)
